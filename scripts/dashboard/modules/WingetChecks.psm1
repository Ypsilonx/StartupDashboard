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
Objekty Id, Name, Path a SessionId. Path je prázdná, pokud ji nejde přečíst.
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

        [PSCustomObject]@{
            Id = $process.Id
            Name = $process.ProcessName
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
Najde instalační složky aplikace podle záznamů z registru.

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
        $location = $entry.InstallLocation.Trim().Trim('"').TrimEnd('\')
        if (Test-AppFolder -Path $location) {
            $location
            continue
        }

        # DisplayIcon bývá "cesta\app.exe,0".
        $icon = ($entry.DisplayIcon -replace ',\s*-?\d+\s*$', '').Trim().Trim('"')
        if ($icon -match '^[A-Za-z]:\\.+\\') {
            $iconFolder = [System.IO.Path]::GetDirectoryName($icon)
            if (Test-AppFolder -Path $iconFolder) {
                $iconFolder
            }
        }
    }

    return @($folders | Select-Object -Unique)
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
Text (všechny nálezy česky), Processes (Id, Name, Path) a CanClose (smí se nabídnout zavření).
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

        # Proces správce nebo služba cestu neprozradí, pozná se jen podle názvu EXE ve složce aplikace.
        $folderPrograms = @(foreach ($folder in $folders) {
            Get-ChildItem -LiteralPath $folder -Filter '*.exe' -File -ErrorAction SilentlyContinue | ForEach-Object BaseName
        })

        $blockers = @(foreach ($process in $running) {
            $matchesFolder = $false
            foreach ($folder in $folders) {
                if ($process.Path.StartsWith("$folder\", [StringComparison]::OrdinalIgnoreCase)) {
                    $matchesFolder = $true
                }
            }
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

        [PSCustomObject]@{
            Id = $update.Id
            State = $findings[0][0]
            Text = (($findings | ForEach-Object { $_[1] }) -join ', ')
            Processes = @($blockers | Select-Object -Property Id, Name, Path)
            CanClose = $canClose
        }
    }
}

<#
.SYNOPSIS
Zavře procesy, které brání aktualizaci.

.DESCRIPTION
Bez -Force jen požádá okna o zavření (jako křížek), takže se aplikace může zeptat na uložení práce.
Blokuje až po dobu limitu, volej ji mimo UI vlákno.

.PARAMETER ProcessId
Id procesů z čerstvého výsledku Get-UpgradeCheck.

.PARAMETER TimeoutSeconds
Jak dlouho čekat na ukončení.

.PARAMETER Force
Ukončí procesy násilně, neuložená práce se ztratí. Použij až po výslovném potvrzení uživatelem.

.OUTPUTS
Objekty Id a Name procesů, které stále běží.
#>
function Stop-UpgradeBlocker {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [int[]]$ProcessId,

        [Parameter()]
        [int]$TimeoutSeconds = 10,

        [Parameter()]
        [switch]$Force
    )

    $requested = $false
    foreach ($process in @(Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)) {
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
        while ([DateTime]::UtcNow -lt $deadline -and @(Get-Process -Id $ProcessId -ErrorAction SilentlyContinue).Count -gt 0) {
            Start-Sleep -Milliseconds 200
        }
    }

    return @(Get-Process -Id $ProcessId -ErrorAction SilentlyContinue |
        ForEach-Object { [PSCustomObject]@{ Id = $_.Id; Name = $_.ProcessName } })
}

Export-ModuleMember -Function Get-UpgradeCheck, Stop-UpgradeBlocker
