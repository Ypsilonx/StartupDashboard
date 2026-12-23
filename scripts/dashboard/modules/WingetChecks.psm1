Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Aplikace, u kterých instalační složku nejde zjistit z registru. Klíč je maska Id z wingetu.
#   Processes - názvy procesů, Package - název balíčku MSIX,
#   KeepOpen  - nikdy nenabízet zavření (v terminálu může běžet práce i sám dashboard).
$script:KnownApps = [ordered]@{
    'OpenJS.NodeJS*'                    = @{ Processes = @('node') }
    'GitHub.cli'                        = @{ Processes = @('gh') }
    'Python.Launcher'                   = @{ Processes = @('py', 'pyw') }
    'Rustlang.Rustup'                   = @{ Processes = @('rustup', 'cargo', 'rustc') }
    'icsharpcode.ILSpy'                 = @{ Processes = @('ILSpy') }
    'Microsoft.Teams'                   = @{ Package = 'MSTeams' }
    'Microsoft.WindowsTerminal'         = @{ Package = 'Microsoft.WindowsTerminal'; KeepOpen = $true }
    'Microsoft.WindowsTerminal.Preview' = @{ Package = 'Microsoft.WindowsTerminalPreview'; KeepOpen = $true }
    'Microsoft.PowerShell'              = @{ Processes = @('pwsh'); KeepOpen = $true }
}

# Do jaké hloubky hledat programy ve složce aplikace.
$script:ProgramSearchDepth = 3

<#
.SYNOPSIS
Načte záznamy o nainstalovaných aplikacích z registru (počítač i uživatel).

.OUTPUTS
Objekty Name, InstallLocation a DisplayIcon.
#>
function Get-UninstallEntry {
    [CmdletBinding()]
    param()

    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($entry in (Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue)) {
        if ($entry.PSObject.Properties['DisplayName']) {
            [PSCustomObject]@{
                Name = [string]$entry.DisplayName
                InstallLocation = if ($entry.PSObject.Properties['InstallLocation']) { [string]$entry.InstallLocation } else { '' }
                DisplayIcon = if ($entry.PSObject.Properties['DisplayIcon']) { [string]$entry.DisplayIcon } else { '' }
            }
        }
    }
}

<#
.SYNOPSIS
Načte běžící procesy se skutečnou cestou (rozbalí symlinky, např. WinGet\Links).

.OUTPUTS
Objekty Id, Name, Path, SessionId a StartTime. Path je prázdná a StartTime $null, pokud je nejde přečíst.
#>
function Get-RunningProcess {
    [CmdletBinding()]
    param()

    $resolvedPaths = @{}
    foreach ($process in Get-Process) {
        $path = [string]$process.Path
        if ($path -ne '' -and -not $resolvedPaths.ContainsKey($path)) {
            $resolvedPaths[$path] = $path
            try {
                $target = [System.IO.File]::ResolveLinkTarget($path, $true)
                if ($null -ne $target) {
                    $resolvedPaths[$path] = $target.FullName
                }
            }
            catch {
                # Soubor nemusí být čitelný nebo už neexistuje, stačí původní cesta.
            }
        }

        $startTime = $null
        try {
            $startTime = $process.StartTime
        }
        catch {
            # Procesy správce a služby čas spuštění neprozradí; ty se stejně nezavírají.
        }

        [PSCustomObject]@{
            Id = $process.Id
            Name = $process.ProcessName
            StartTime = $startTime
            Path = if ($path -ne '') { $resolvedPaths[$path] } else { '' }
            SessionId = $process.SessionId
        }
    }
}

<#
.SYNOPSIS
Posoudí, jestli složka patří jen jedné aplikaci, a tedy podle ní jde hledat její procesy.

.PARAMETER Path
Cesta ke složce.

.OUTPUTS
System.Boolean
#>
function Test-AppFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Path
    )

    if ($Path -eq '' -or $Path -match '^[A-Za-z]:$') {
        return $false
    }

    $sharedFolders = @(
        $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:LOCALAPPDATA, $env:APPDATA,
        $env:USERPROFILE, (Join-Path -Path $env:LOCALAPPDATA -ChildPath 'Programs')
    )
    if ($Path -in $sharedFolders) {
        return $false
    }

    # Package Cache drží jen instalátory, žádná aplikace z ní neběží.
    foreach ($root in $env:windir, (Join-Path -Path $env:ProgramData -ChildPath 'Package Cache')) {
        if ("$Path\".StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) {
            return $false
        }
    }

    return Test-Path -LiteralPath $Path -PathType Container
}

<#
.SYNOPSIS
Převede cestu z registru na skutečnou, aby šla porovnat s cestou procesu.

.PARAMETER Path
Cesta, i s uvozovkami, lomítky "/" nebo přes junction.

.OUTPUTS
System.String - prázdný řetězec, pokud nejde o absolutní cestu.
#>
function Resolve-AppPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Path
    )

    $trimmed = $Path.Trim().Trim('"')
    if ($trimmed -notmatch '^[A-Za-z]:[\\/]') {
        return ''
    }

    try {
        $fullPath = [System.IO.Path]::GetFullPath($trimmed).TrimEnd('\')
        if ([System.IO.Directory]::Exists($fullPath)) {
            $target = [System.IO.Directory]::ResolveLinkTarget($fullPath, $true)
            if ($null -ne $target) {
                return $target.FullName.TrimEnd('\')
            }
        }
        return $fullPath
    }
    catch {
        return ''
    }
}

<#
.SYNOPSIS
Najde programy ve složce aplikace, bez odinstalátorů.

.PARAMETER Path
Složka aplikace.

.PARAMETER Depth
Kolik úrovní podsložek prohledat.

.OUTPUTS
System.String[] - úplné cesty k EXE.
#>
function Get-FolderProgram {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [int]$Depth
    )

    $options = [System.IO.EnumerationOptions]::new()
    $options.RecurseSubdirectories = $Depth -gt 0
    $options.MaxRecursionDepth = $Depth
    $options.IgnoreInaccessible = $true
    return @([System.IO.Directory]::EnumerateFiles($Path, '*.exe', $options) |
        Where-Object { [System.IO.Path]::GetFileName($_) -notmatch '^unins' })
}

<#
.SYNOPSIS
Vrátí složky, na které odkazuje záznam v registru, bez ověření.

.PARAMETER Entry
Záznam z Get-UninstallEntry.

.OUTPUTS
Objekt InstallFolder a IconFolder, chybějící je prázdný řetězec.
#>
function Get-EntryFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Entry
    )

    # DisplayIcon bývá "cesta\app.exe,0".
    $icon = Resolve-AppPath -Path ($Entry.DisplayIcon -replace ',\s*-?\d+\s*$', '')
    return [PSCustomObject]@{
        InstallFolder = Resolve-AppPath -Path $Entry.InstallLocation
        IconFolder = if ($icon -ne '') { [string][System.IO.Path]::GetDirectoryName($icon) } else { '' }
    }
}

<#
.SYNOPSIS
Najde instalační složky aplikace podle záznamů z registru.

.DESCRIPTION
Složka bez jediného programu se nebere: hledání procesů by v ní nic nenašlo a vyšlo by falešné "OK".

.PARAMETER Entries
Záznamy z Get-UninstallEntry patřící aplikaci.

.OUTPUTS
System.String[]
#>
function Get-AppFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Entries
    )

    $folders = foreach ($entry in $Entries) {
        $entryFolder = Get-EntryFolder -Entry $entry
        if ((Test-AppFolder -Path $entryFolder.InstallFolder) -and @(Get-FolderProgram -Path $entryFolder.InstallFolder -Depth $script:ProgramSearchDepth).Count -gt 0) {
            $entryFolder.InstallFolder
        }
        elseif ((Test-AppFolder -Path $entryFolder.IconFolder) -and @(Get-FolderProgram -Path $entryFolder.IconFolder -Depth 0).Count -gt 0) {
            $entryFolder.IconFolder
        }
    }

    return @($folders | Select-Object -Unique)
}

<#
.SYNOPSIS
Zjistí, jestli cesta leží v některé ze složek.

.PARAMETER Path
Cesta k souboru.

.PARAMETER Folders
Složky bez lomítka na konci.

.OUTPUTS
System.Boolean
#>
function Test-PathInFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Folders
    )

    foreach ($folder in $Folders) {
        if ($Path.StartsWith("$folder\", [StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

<#
.SYNOPSIS
Zjistí z hlavičky EXE, jestli jde o program pro příkazovou řádku.

.PARAMETER Path
Cesta k EXE.

.OUTPUTS
System.Boolean - $true i tehdy, když soubor nejde přečíst (opatrnější varianta, nenabízí zavření).
#>
function Test-ConsoleProgram {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Path
    )

    try {
        $stream = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite, Delete')
        try {
            $reader = [System.IO.BinaryReader]::new($stream)
            # Na 0x3C je adresa PE hlavičky, 92 bajtů za ní pole Subsystem (3 = konzole).
            $stream.Position = 0x3C
            $stream.Position = $reader.ReadInt32() + 92
            return $reader.ReadUInt16() -eq 3
        }
        finally {
            $stream.Dispose()
        }
    }
    catch {
        return $true
    }
}

<#
.SYNOPSIS
Vrátí Id vlastního procesu a všech jeho rodičů (terminál, ze kterého dashboard běží).

.OUTPUTS
System.Int32[]
#>
function Get-OwnProcessChain {
    [CmdletBinding()]
    param()

    $chain = [System.Collections.Generic.List[int]]::new()
    $process = Get-Process -Id $PID
    while ($null -ne $process -and -not $chain.Contains($process.Id)) {
        $chain.Add($process.Id)
        $process = $process.Parent
    }
    return $chain.ToArray()
}

<#
.SYNOPSIS
Zkontroluje aplikace před aktualizací: jestli běží, nejsou nainstalované dvakrát a mají známou verzi.

.PARAMETER Updates
Položky z Get-AvailableSoftwareUpdates.

.OUTPUTS
Pro každou položku objekt s vlastnostmi:
Id, State ('Running', 'Duplicate', 'UnknownVersion', 'Unverified', 'Ok' - platí první, který sedí),
Text (všechny nálezy česky), Processes (Id, Name, Path, StartTime), CanClose (smí se nabídnout zavření)
a InstallFolder (složka z registru, prázdná, pokud není jednoznačná).
#>
function Get-UpgradeCheck {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Updates
    )

    $entries = @(Get-UninstallEntry)
    $running = @(Get-RunningProcess)
    $ownChain = @(Get-OwnProcessChain)
    $ownSession = (Get-Process -Id $PID).SessionId
    $packages = @(Get-AppxPackage)
    $entryFolders = @(foreach ($entry in $entries) {
        $entryFolder = Get-EntryFolder -Entry $entry
        foreach ($path in $entryFolder.InstallFolder, $entryFolder.IconFolder) {
            if ($path -ne '') {
                [PSCustomObject]@{ Name = $entry.Name; Path = $path }
            }
        }
    })

    foreach ($update in $Updates) {
        $knownApp = @{}
        foreach ($pattern in $script:KnownApps.Keys) {
            if ($update.Id -like $pattern) {
                $knownApp = $script:KnownApps[$pattern]
            }
        }

        $appEntries = @($entries | Where-Object { $_.Name -eq $update.Name })
        $folders = @(Get-AppFolder -Entries $appEntries)
        if ($folders.Count -eq 0) {
            $packageName = if ($knownApp.ContainsKey('Package')) { $knownApp.Package } else { $update.Id }
            $folders = @($packages | Where-Object { $_.Name -eq $packageName } | ForEach-Object { [string]$_.InstallLocation })
        }
        $processNames = @(if ($knownApp.ContainsKey('Processes')) { $knownApp.Processes })

        # Uvnitř složky můžou být jiné aplikace (hry ve složce Steamu), jejich procesy se nepočítají.
        $nestedFolders = @($entryFolders | Where-Object {
            $_.Name -ne $update.Name -and (Test-PathInFolder -Path $_.Path -Folders $folders)
        } | ForEach-Object Path | Select-Object -Unique)

        # Proces správce nebo služba cestu neprozradí, pozná se jen podle názvu EXE ve složce aplikace.
        $folderPrograms = @(foreach ($folder in $folders) {
            foreach ($program in (Get-FolderProgram -Path $folder -Depth $script:ProgramSearchDepth)) {
                if (-not (Test-PathInFolder -Path $program -Folders $nestedFolders)) {
                    [System.IO.Path]::GetFileNameWithoutExtension($program)
                }
            }
        })

        $blockers = @(foreach ($process in $running) {
            $matchesFolder = (Test-PathInFolder -Path $process.Path -Folders $folders) -and -not (Test-PathInFolder -Path $process.Path -Folders $nestedFolders)
            if ($matchesFolder -or $process.Name -in $processNames -or ($process.Path -eq '' -and $process.Name -in $folderPrograms)) {
                $process
            }
        })

        # Balíčky ze Store se jmenují "Vydavatel.Aplikace", porovnává se poslední část.
        $storeCopy = @($packages | Where-Object {
            $appEntries.Count -gt 0 -and [string]$_.SignatureKind -eq 'Store' -and ($_.Name -split '\.')[-1] -eq ($update.Name -replace '\s', '')
        })

        $findings = [System.Collections.Generic.List[object]]::new()
        if ($blockers.Count -gt 0) {
            $findings.Add(@('Running', ('Běží ({0}×)' -f $blockers.Count)))
        }
        if ($storeCopy.Count -gt 0) {
            $findings.Add(@('Duplicate', 'Dvě instalace (i ze Store)'))
        }
        if ($update.CurrentVersion -eq 'Unknown') {
            $findings.Add(@('UnknownVersion', 'Neznámá verze'))
        }
        if ($blockers.Count -eq 0 -and $folders.Count -eq 0 -and $processNames.Count -eq 0) {
            $findings.Add(@('Unverified', 'Nelze ověřit, zda běží'))
        }
        if ($findings.Count -eq 0) {
            $findings.Add(@('Ok', 'OK'))
        }

        # Zavřít jde jen okenní aplikaci přihlášeného uživatele bez práv správce, na které dashboard sám neběží.
        $canClose = $false
        if ($blockers.Count -gt 0 -and -not $knownApp.ContainsKey('KeepOpen')) {
            $foreign = @($blockers | Where-Object { $_.Id -in $ownChain -or $_.SessionId -ne $ownSession -or $_.Path -eq '' })
            $windowed = @($blockers | Where-Object { -not (Test-ConsoleProgram -Path $_.Path) })
            $canClose = $foreign.Count -eq 0 -and $windowed.Count -gt 0
        }

        # Do téhle složky může winget instalovat, proto musí být jistá: jediný záznam v registru,
        # program přímo v ní a uvnitř žádná jiná aplikace. Složka ikony se nebere, může to být podsložka.
        $installFolder = ''
        if ($appEntries.Count -eq 1 -and $nestedFolders.Count -eq 0) {
            $candidate = (Get-EntryFolder -Entry $appEntries[0]).InstallFolder
            if ((Test-AppFolder -Path $candidate) -and @(Get-FolderProgram -Path $candidate -Depth 0).Count -gt 0) {
                $installFolder = $candidate
            }
        }

        [PSCustomObject]@{
            Id = $update.Id
            State = $findings[0][0]
            Text = (($findings | ForEach-Object { $_[1] }) -join ', ')
            Processes = @($blockers | Select-Object -Property Id, Name, Path, StartTime)
            CanClose = $canClose
            InstallFolder = $installFolder
        }
    }
}

<#
.SYNOPSIS
Vrátí z daných procesů ty, které stále běží.

.DESCRIPTION
Porovnává i čas spuštění: Windows můžou Id skončeného procesu přidělit úplně jinému programu.

.PARAMETER Processes
Procesy z Get-UpgradeCheck.

.OUTPUTS
System.Diagnostics.Process[]
#>
function Get-LiveProcess {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Processes
    )

    foreach ($expected in $Processes) {
        $process = Get-Process -Id $expected.Id -ErrorAction SilentlyContinue
        if ($null -eq $process -or $null -eq $expected.StartTime) {
            continue
        }
        try {
            if ($process.StartTime -eq $expected.StartTime) {
                $process
            }
        }
        catch {
            # Proces mezitím skončil.
        }
    }
}

<#
.SYNOPSIS
Zavře procesy, které brání aktualizaci.

.DESCRIPTION
Bez -Force jen požádá okna o zavření (jako křížek), takže se aplikace může zeptat na uložení práce.
Blokuje až po dobu limitu, volej ji mimo UI vlákno.

.PARAMETER Processes
Procesy z výsledku Get-UpgradeCheck.

.PARAMETER TimeoutSeconds
Jak dlouho čekat na ukončení.

.PARAMETER Force
Ukončí procesy násilně, neuložená práce se ztratí. Použij až po výslovném potvrzení uživatelem.

.OUTPUTS
System.Void - jestli něco běží dál, zjisti novým Get-UpgradeCheck.
#>
function Stop-UpgradeBlocker {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Processes,

        [Parameter()]
        [int]$TimeoutSeconds = 10,

        [Parameter()]
        [switch]$Force
    )

    $requested = $false
    foreach ($process in @(Get-LiveProcess -Processes $Processes)) {
        if ($Force) {
            Stop-Process -InputObject $process -Force -ErrorAction SilentlyContinue
            $requested = $true
        }
        elseif ($process.MainWindowHandle -ne [IntPtr]::Zero) {
            $requested = $process.CloseMainWindow() -or $requested
        }
    }

    # Aplikace schovaná v liště okno nemá, není na co čekat.
    if ($requested) {
        $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
        while ([DateTime]::UtcNow -lt $deadline -and @(Get-LiveProcess -Processes $Processes).Count -gt 0) {
            Start-Sleep -Milliseconds 200
        }
    }
}

Export-ModuleMember -Function Get-UpgradeCheck, Stop-UpgradeBlocker
