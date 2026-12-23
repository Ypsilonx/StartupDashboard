Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing

# Položky knihovny, které nejsou hry. Typ v lokálních souborech Steamu není, proto ruční seznam appid.
$script:HiddenSteamApps = @(
    '228980'    # Steamworks Common Redistributables
    '365670'    # Blender
)

<#
.SYNOPSIS
Přečte hodnotu klíče z textu ve formátu VDF/ACF.

.PARAMETER Text
Obsah souboru.

.PARAMETER Key
Název klíče.

.OUTPUTS
System.String[] - všechny výskyty v pořadí souboru.
#>
function Get-VdfValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [string]$Key
    )

    $pattern = '"{0}"\s+"((?:[^"\\]|\\.)*)"' -f [regex]::Escape($Key)
    foreach ($match in [regex]::Matches($Text, $pattern, 'IgnoreCase')) {
        $match.Groups[1].Value -replace '\\(.)', '$1'
    }
}

<#
.SYNOPSIS
Najde uložený obal hry na výšku.

.PARAMETER CacheDirectory
Složka hry v appcache\librarycache.

.OUTPUTS
System.String - prázdný řetězec, pokud obal není.
#>
function Find-SteamCover {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$CacheDirectory
    )

    # Starší hry mají library_600x900 přímo ve složce, novější library_capsule v podsložce s hashem.
    $cover = Get-ChildItem -LiteralPath $CacheDirectory -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^library_(600x900|capsule)(_[a-z]+)?\.(jpg|png)$' } |
        Sort-Object { $_.Name.Length }, Name |
        Select-Object -First 1
    if ($null -eq $cover) {
        return ''
    }
    return $cover.FullName
}

<#
.SYNOPSIS
Vrátí nainstalované hry ze všech knihoven Steamu, naposledy hrané první.

.PARAMETER SteamPath
Složka Steamu, výchozí je z registru aktuálního uživatele.

.OUTPUTS
System.Object[] s vlastnostmi Id, Name, LastPlayed (DateTime, nebo $null) a CoverPath.
#>
function Get-SteamGames {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$SteamPath = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty SteamPath -ErrorAction SilentlyContinue)
    )

    $libraryFile = if ($SteamPath) { Join-Path $SteamPath 'steamapps\libraryfolders.vdf' } else { '' }
    if ($libraryFile -eq '' -or -not (Test-Path -LiteralPath $libraryFile)) {
        throw 'Steam na tomto počítači není nainstalovaný.'
    }

    $games = foreach ($library in Get-VdfValue -Text (Get-Content -LiteralPath $libraryFile -Raw -Encoding UTF8) -Key 'path') {
        # Knihovna na odpojeném disku se jen přeskočí (Join-Path by na neexistujícím disku skončil chybou).
        foreach ($manifest in Get-ChildItem -Path ([System.IO.Path]::Combine($library, 'steamapps\appmanifest_*.acf')) -ErrorAction SilentlyContinue) {
            $text = [string](Get-Content -LiteralPath $manifest.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)
            $id = [string](Get-VdfValue -Text $text -Key 'appid' | Select-Object -First 1)
            $name = [string](Get-VdfValue -Text $text -Key 'name' | Select-Object -First 1)
            $state = [int](Get-VdfValue -Text $text -Key 'StateFlags' | Select-Object -First 1)
            # Bit 4 = plně nainstalováno; hra, která se teprve stahuje, ho nemá.
            if ($id -eq '' -or $name -eq '' -or -not ($state -band 4) -or $id -in $script:HiddenSteamApps) {
                continue
            }

            $played = [long](Get-VdfValue -Text $text -Key 'LastPlayed' | Select-Object -First 1)
            [PSCustomObject]@{
                Id = $id
                Name = $name
                LastPlayed = if ($played -gt 0) { [DateTimeOffset]::FromUnixTimeSeconds($played).LocalDateTime } else { $null }
                CoverPath = Find-SteamCover -CacheDirectory (Join-Path $SteamPath "appcache\librarycache\$id")
            }
        }
    }

    return @($games | Sort-Object @{ Expression = { if ($null -eq $_.LastPlayed) { [datetime]::MinValue } else { $_.LastPlayed } }; Descending = $true }, Name)
}

<#
.SYNOPSIS
Načte obrázek zmenšený na zadanou velikost.

.PARAMETER Path
Cesta k obrázku.

.PARAMETER Size
Cílová velikost v pixelech.

.OUTPUTS
System.Drawing.Bitmap, nebo $null, pokud obrázek nejde přečíst. Uvolňuje ho volající.
#>
function Get-SteamCoverImage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [System.Drawing.Size]$Size
    )

    if ($Path -eq '') {
        return $null
    }

    $source = $null
    try {
        $source = [System.Drawing.Image]::FromFile($Path)
        return [System.Drawing.Bitmap]::new($source, $Size)
    }
    catch {
        return $null
    }
    finally {
        # Otevřený obrázek by držel soubor zamčený pro Steam.
        if ($null -ne $source) {
            $source.Dispose()
        }
    }
}

Export-ModuleMember -Function Get-SteamGames, Get-SteamCoverImage
