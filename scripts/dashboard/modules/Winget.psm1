Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:LogDirectory = Join-Path -Path $PSScriptRoot -ChildPath '..\logs'
$script:MaxLogCount = 20

# Limit pro dotazy (seznam, verze, popis chyby). Instalace limit nemá, může trvat dlouho.
$script:QueryTimeoutSeconds = 120

# Známé kódy wingetu: příčina a další krok pro uživatele. Kódy mimo tabulku doplní 'winget error'.
$script:ExitCodeInfo = @{
    '0x8A150101' = @('Aplikace právě běží.', 'Zavři ji a zkus aktualizaci znovu.')
    '0x8A150103' = @('Některý ze souborů aplikace se právě používá.', 'Zavři aplikaci a zkus aktualizaci znovu.')
    '0x8A150111' = @('Aplikaci právě používá jiný program.', 'Zavři související programy a zkus aktualizaci znovu.')
    '0x8A150102' = @('Právě probíhá jiná instalace.', 'Počkej na její dokončení a zkus to znovu.')
    '0x8A150109' = @('Aktualizace se dokončí až po restartu.', 'Restartuj počítač.')
    '0x8A15010C' = @('Instalace byla zrušena (např. v okně UAC).', 'Zkus ji znovu a potvrď oprávnění správce.')
    '0x800704C7' = @('Instalace byla zrušena (např. v okně UAC).', 'Zkus ji znovu a potvrď oprávnění správce.')
    '0x8A15002B' = @('Pro tuto instalaci není použitelná aktualizace.', 'Aktualizuj přímo v aplikaci nebo z webu výrobce.')
    '0x8A150011' = @('Stažený instalátor nesouhlasí s kontrolním součtem.', 'Počkej na opravu katalogu wingetu, kontrolu neobcházej.')
    '0x8A15005F' = @('Balíček potřebuje znát složku instalace a tu se nepodařilo zjistit.', 'Aktualizuj přímo v aplikaci nebo z webu výrobce.')
    '0x8A150014' = @('Winget aplikaci nenašel.', 'Obnov seznam, možná už je odinstalovaná.')
}

# Kódy samotných instalátorů. Čísla si volí výrobce, proto kód platný jen pro jednu aplikaci má tvar 'Id:kód'.
$script:InstallerCodeInfo = @{
    '1603' = @('Instalátor Windows selhal (kód 1603), často kvůli chybějícím právům správce.', 'Aktualizuj přímo v aplikaci nebo spusť instalátor z webu výrobce jako správce.')
    '3221225786' = @('Instalátor byl přerušen, nejspíš zavřením jeho okna.', 'Obnov seznam. Pokud v něm aplikace zůstala, zkus aktualizaci znovu.')
    'OBSProject.OBSStudio:6' = @('Soubory OBS se právě používají.', 'Zavři OBS i prohlížeče a zkus to znovu.')
}

<#
.SYNOPSIS
Spustí winget na popředí volajícího vlákna a vrátí návratový kód a výstup.

.DESCRIPTION
Výstup jde do souboru, ne přes konzoli: winget píše UTF-8, ale konzole mívá kódování ibm852
a české názvy by se rozbily. Do souboru se navíc zapisuje průběžně, takže z něj jde číst fáze.

.PARAMETER Arguments
Argumenty příkazové řádky wingetu.

.PARAMETER OutputPath
Soubor pro výstup.

.PARAMETER TimeoutSeconds
Po této době se winget ukončí a vyhodí se výjimka. 0 = bez limitu.

.OUTPUTS
System.Management.Automation.PSCustomObject s vlastnostmi ExitCode a Text.
#>
function Invoke-WingetCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [Parameter()]
        [int]$TimeoutSeconds = 0
    )

    $process = Start-Process -FilePath 'winget' -ArgumentList $Arguments -RedirectStandardOutput $OutputPath -WindowStyle Hidden -PassThru
    # Bez načtení Handle by po skončení procesu zůstal ExitCode prázdný.
    $null = $process.Handle
    $timeout = if ($TimeoutSeconds -gt 0) { $TimeoutSeconds * 1000 } else { -1 }
    if (-not $process.WaitForExit($timeout)) {
        $process.Kill($true)
        throw ('winget neodpověděl do {0} s' -f $TimeoutSeconds)
    }

    return [PSCustomObject]@{
        ExitCode = $process.ExitCode
        Text = [string](Get-Content -LiteralPath $OutputPath -Raw -Encoding UTF8)
    }
}

<#
.SYNOPSIS
Spustí winget s výstupem do dočasného souboru, který po přečtení smaže.

.PARAMETER Arguments
Argumenty příkazové řádky wingetu.

.OUTPUTS
System.Management.Automation.PSCustomObject s vlastnostmi ExitCode a Text.
#>
function Invoke-WingetQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $outputPath = [System.IO.Path]::GetTempFileName()
    try {
        return Invoke-WingetCommand -Arguments $Arguments -OutputPath $outputPath -TimeoutSeconds $script:QueryTimeoutSeconds
    }
    finally {
        Remove-Item -LiteralPath $outputPath -ErrorAction SilentlyContinue
    }
}

<#
.SYNOPSIS
Převede textovou tabulku z 'winget upgrade' nebo 'winget list' na objekty.

.PARAMETER Text
Výstup wingetu.

.OUTPUTS
Objekty Name, Id, CurrentVersion, AvailableVersion, Source. Nic, pokud winget hlásí, že nic nenašel.
Výjimka, pokud výstup nejde přečíst.
#>
function ConvertFrom-WingetUpgradeTable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text
    )

    # Animace průběhu přepisuje řádek přes CR, platí jen text za posledním z nich.
    # Široké znaky (čínština, japonština...) zabírají v tabulce dva sloupce. Doplněním výplně za
    # každý z nich odpovídá pozice v řetězci sloupci na obrazovce; z hodnot se výplň zase odstraní.
    $filler = [string][char]0
    $wideCharacters = '[\u1100-\u115F\u2E80-\uA4CF\uAC00-\uD7A3\uF900-\uFAFF\uFE30-\uFE6F\uFF00-\uFF60\uFFE0-\uFFE6]'
    $lines = @($Text -split "`r?`n" | ForEach-Object { $_ -replace '^.*\r', '' -replace $wideCharacters, "`$0$filler" })

    # Winget zarovnává sloupce na pevnou šířku znaků (ne vždy 2+ mezerami mezi sloupci),
    # proto se pozice sloupců berou z hlavičky a hodnoty se vyřezávají podle nich.
    $columns = $null
    $headerFound = $false
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($line in $lines) {
        if ($line -match '^Name\s+Id\s+Version(\s+Available)?(\s+Source)?\s*$') {
            $headerFound = $true
            $columns = @{}
            foreach ($columnName in 'Name', 'Id', 'Version', 'Available', 'Source') {
                $columns[$columnName] = $line.IndexOf($columnName)
            }
            continue
        }

        if ($null -eq $columns -or $line -match '^-+\s*$') {
            continue
        }

        # Souhrnný text za tabulkou (např. "33 upgrades available.") nemá na místě Id platnou hodnotu.
        $id = ''
        if ($line.Length -gt $columns.Version) {
            $id = $line.Substring($columns.Id, $columns.Version - $columns.Id).Trim()
        }
        if ($id -eq '' -or $id -match '\s' -or $line[$columns.Id - 1] -ne ' ') {
            $columns = $null
            continue
        }

        $versionEnd = @($columns.Available, $columns.Source, $line.Length | Where-Object { $_ -ge 0 })[0]
        $versionEnd = [Math]::Min($versionEnd, $line.Length)
        $available = ''
        if ($columns.Available -ge 0 -and $line.Length -gt $columns.Available) {
            $availableEnd = if ($columns.Source -ge 0) { [Math]::Min($columns.Source, $line.Length) } else { $line.Length }
            $available = $line.Substring($columns.Available, $availableEnd - $columns.Available).Trim()
        }
        $source = ''
        if ($columns.Source -ge 0 -and $line.Length -gt $columns.Source) {
            $source = $line.Substring($columns.Source).Trim()
        }

        $rows.Add([PSCustomObject]@{
            Name = $line.Substring(0, $columns.Id).Replace($filler, '').Trim()
            Id = $id
            CurrentVersion = $line.Substring($columns.Version, $versionEnd - $columns.Version).Trim()
            AvailableVersion = $available
            Source = $source
        })
    }

    if (-not $headerFound -and $Text -notmatch 'No installed package found|No available upgrade found') {
        throw 'Výstup wingetu se nepodařilo přečíst.'
    }

    # Pojistka: neúplný seznam se nesmí tvářit jako úplný.
    if ($Text -match '(?m)^\s*(\d+) upgrades? available' -and $rows.Count -lt [int]$matches[1]) {
        throw ('Výstup wingetu se nepodařilo přečíst celý ({0} z {1} aplikací).' -f $rows.Count, $matches[1])
    }

    return $rows
}

<#
.SYNOPSIS
Načte dostupné aktualizace aplikací pomocí wingetu.

.OUTPUTS
System.Collections.Specialized.OrderedDictionary s klíči Status, Updates a RawOutput.
#>
function Get-AvailableSoftwareUpdates {
    [CmdletBinding()]
    param()

    if ($null -eq (Get-Command winget -ErrorAction SilentlyContinue)) {
        return [ordered]@{
            Status = 'winget není dostupný'
            Updates = @()
            RawOutput = 'Příkaz winget nebyl nalezen.'
        }
    }

    $raw = ''
    try {
        $result = Invoke-WingetQuery -Arguments 'upgrade', '--include-unknown', '--accept-source-agreements', '--disable-interactivity'
        $raw = $result.Text.Trim()
        $updates = @(ConvertFrom-WingetUpgradeTable -Text $raw)
        $status = if ($updates.Count -gt 0) { 'OK' } else { 'Všechny aplikace jsou aktuální' }
    }
    catch {
        $updates = @()
        $status = 'Chyba wingetu: {0}' -f $_.Exception.Message
    }

    return [ordered]@{
        Status = $status
        Updates = $updates
        RawOutput = $raw
    }
}

<#
.SYNOPSIS
Zjistí nainstalovanou verzi aplikace.

.PARAMETER Id
Identifikátor aplikace ve wingetu.

.OUTPUTS
System.String nebo $null, pokud ji winget nezná.
#>
function Get-WingetInstalledVersion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id
    )

    try {
        $result = Invoke-WingetQuery -Arguments 'list', '--id', $Id, '--exact', '--accept-source-agreements', '--disable-interactivity'
        $versions = @(ConvertFrom-WingetUpgradeTable -Text $result.Text | ForEach-Object CurrentVersion)
    }
    catch {
        return $null
    }

    if ($versions.Count -eq 0 -or $versions -contains 'Unknown') {
        return $null
    }
    return ($versions -join ', ')
}

<#
.SYNOPSIS
Přeloží návratový kód wingetu na českou příčinu a další krok.

.PARAMETER ExitCode
Návratový kód procesu winget (záporná čísla jsou běžná).

.PARAMETER LogText
Výstup wingetu; použije se jen pro kód samotného instalátoru.

.PARAMETER Id
Identifikátor aplikace, kvůli kódům platným jen pro ni.

.OUTPUTS
System.Management.Automation.PSCustomObject s vlastnostmi Hex, Success, Cause a NextStep.
#>
function Resolve-WingetExitCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [int]$ExitCode,

        [Parameter()]
        [AllowEmptyString()]
        [string]$LogText = '',

        [Parameter()]
        [AllowEmptyString()]
        [string]$Id = ''
    )

    $installerCode = if ($LogText -match 'exit code:\s*(-?\w+)') { $matches[1] } else { '' }
    $hex = '0x{0:X8}' -f $ExitCode
    if ($ExitCode -eq 0) {
        $info = @('Aktualizace proběhla.', '')
    }
    elseif ($script:ExitCodeInfo.ContainsKey($hex)) {
        $info = $script:ExitCodeInfo[$hex]
    }
    elseif ($script:InstallerCodeInfo.ContainsKey("${Id}:$installerCode")) {
        $info = $script:InstallerCodeInfo["${Id}:$installerCode"]
    }
    elseif ($script:InstallerCodeInfo.ContainsKey($installerCode)) {
        $info = $script:InstallerCodeInfo[$installerCode]
    }
    else {
        $cause = 'Winget skončil s kódem {0}.' -f $hex
        try {
            $description = @((Invoke-WingetQuery -Arguments 'error', $hex, '--disable-interactivity').Text -split "`r?`n" |
                Where-Object { $_.Trim() -ne '' })
            if ($description.Count -ge 2) {
                $cause = '{0} ({1})' -f $description[1].Trim(), $hex
            }
        }
        catch {
            # Popis je jen doplněk, kód samotný uživatel uvidí i bez něj.
        }
        if ($installerCode -ne '') {
            $cause += ' Instalátor vrátil kód {0}.' -f $installerCode
        }
        $info = @($cause, 'Podrobnosti najdeš v logu.')
    }

    return [PSCustomObject]@{
        Hex = $hex
        # Kód 0x8A150109 znamená nainstalováno, jen zbývá restart.
        Success = ($ExitCode -eq 0 -or $hex -eq '0x8A150109')
        Cause = $info[0]
        NextStep = $info[1]
    }
}

<#
.SYNOPSIS
Určí z průběžného výstupu wingetu, v jaké fázi je aktualizace.

.PARAMETER LogText
Dosavadní výstup wingetu.

.OUTPUTS
System.String - 'Starting', 'Downloading', 'Verifying', 'Installing' nebo 'Finished'.
#>
function Get-WingetPhase {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$LogText
    )

    # Od nejpozdější fáze, protože log obsahuje i řádky těch předchozích.
    if ($LogText -match 'Successfully installed') { return 'Finished' }
    if ($LogText -match 'Starting package (install|uninstall)') { return 'Installing' }
    if ($LogText -match 'Successfully verified') { return 'Verifying' }
    if ($LogText -match '(?m)^\s*Downloading ') { return 'Downloading' }
    return 'Starting'
}

<#
.SYNOPSIS
Připraví cestu pro log aktualizace a smaže nejstarší logy nad limit.

.PARAMETER Id
Identifikátor aplikace ve wingetu.

.OUTPUTS
System.String
#>
function New-WingetLogPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id
    )

    $directory = (New-Item -ItemType Directory -Path $script:LogDirectory -Force).FullName
    Get-ChildItem -LiteralPath $directory -Filter 'winget_*.log' |
        Sort-Object -Property LastWriteTime -Descending |
        Select-Object -Skip ($script:MaxLogCount - 1) |
        Remove-Item -ErrorAction SilentlyContinue

    return Join-Path -Path $directory -ChildPath ('winget_{0}_{1}.log' -f (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'), ($Id -replace '[^\w.+-]', '_'))
}

<#
.SYNOPSIS
Smaže stažené instalátory jedné aplikace. Winget je po neúspěšné instalaci nechává ležet.

.PARAMETER Id
Identifikátor aplikace ve wingetu.

.PARAMETER Root
Složka, kam winget stahuje.

.OUTPUTS
System.Void
#>
function Remove-WingetInstaller {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id,

        [Parameter()]
        [string]$Root = (Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath 'WinGet')
    )

    # Složka se jmenuje Id.verze. Číslice za tečkou odliší např. Microsoft.WindowsTerminal od ...Terminal.Preview.
    $pattern = '^{0}\.v?\d' -f [regex]::Escape($Id)
    $folders = @(Get-ChildItem -LiteralPath $Root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $pattern })
    foreach ($folder in $folders) {
        # Některé instalátory běží dál i po skončení wingetu, těm se soubory brát nesmí.
        $prefix = $folder.FullName + '\'
        if (@(Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 0) {
            Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

<#
.SYNOPSIS
Aktualizuje jednu aplikaci a ověří, jestli se její verze opravdu změnila.

.DESCRIPTION
Blokuje do konce instalace, volej ji mimo UI vlákno. Po skončení smaže stažený instalátor.

.PARAMETER Id
Identifikátor aplikace ve wingetu.

.PARAMETER LogPath
Soubor, do kterého winget průběžně zapisuje výstup (viz New-WingetLogPath).

.PARAMETER InstallFolder
Současná složka aplikace. Použije se jen u balíčků, které ji výslovně vyžadují (např. Battle.net).

.OUTPUTS
Objekt s vlastnostmi ExitCode, Hex, Success, Cause, NextStep, VersionChanged a LogPath.
VersionChanged je $null, pokud verzi nejde zjistit.
#>
function Invoke-WingetUpgrade {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id,

        [Parameter(Mandatory = $true)]
        [string]$LogPath,

        [Parameter()]
        [AllowEmptyString()]
        [string]$InstallFolder = ''
    )

    $versionBefore = Get-WingetInstalledVersion -Id $Id
    $arguments = @(
        'upgrade', '--id', $Id, '--exact', '--silent', '--include-unknown',
        '--accept-source-agreements', '--accept-package-agreements', '--disable-interactivity'
    )
    $result = Invoke-WingetCommand -OutputPath $LogPath -Arguments $arguments
    # 0x8A15005F = balíček vyžaduje složku. Winget to hlásí ještě před stažením, opakování nic nestojí.
    if ($InstallFolder -ne '' -and $result.ExitCode -eq 0x8A15005F) {
        # Uvozovky jsou nutné, Start-Process argumenty s mezerou sám neuzavře.
        $result = Invoke-WingetCommand -OutputPath $LogPath -Arguments ($arguments + '--location' + ('"{0}"' -f $InstallFolder))
    }
    $resolved = Resolve-WingetExitCode -ExitCode $result.ExitCode -LogText $result.Text -Id $Id
    Remove-WingetInstaller -Id $Id

    $versionChanged = $null
    if ($result.ExitCode -eq 0) {
        $versionAfter = Get-WingetInstalledVersion -Id $Id
        if ($null -ne $versionBefore -and $null -ne $versionAfter) {
            $versionChanged = $versionBefore -ne $versionAfter
        }
        if ($versionChanged -eq $false) {
            $resolved.Cause = 'Dokončeno, ale verze se nezměnila.'
            $resolved.NextStep = 'Restartuj aplikaci nebo počítač a obnov seznam.'
        }
    }

    return [PSCustomObject]@{
        ExitCode = $result.ExitCode
        Hex = $resolved.Hex
        Success = $resolved.Success
        Cause = $resolved.Cause
        NextStep = $resolved.NextStep
        VersionChanged = $versionChanged
        LogPath = $LogPath
    }
}

Export-ModuleMember -Function Get-AvailableSoftwareUpdates, ConvertFrom-WingetUpgradeTable, Resolve-WingetExitCode, Get-WingetPhase, New-WingetLogPath, Remove-WingetInstaller, Invoke-WingetUpgrade
