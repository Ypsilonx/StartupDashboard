<#
.SYNOPSIS
Testy čisté logiky modulu Winget (bez Pesteru, nic neinstalují).

.DESCRIPTION
Chrání: parsování tabulky wingetu, rozpoznání nečitelného výstupu, překlad kódů, fáze průběhu a to, že úklid instalátorů nesáhne na jinou aplikaci.
Spuštění: pwsh -NoProfile -File tests/Winget.Tests.ps1
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path -Path $PSScriptRoot -ChildPath '..\scripts\dashboard\modules\Winget.psm1') -Force

$script:Failed = 0

<#
.SYNOPSIS
Porovná hodnotu s očekáváním a vypíše výsledek.
#>
function Assert-Equal {
    param([string]$Name, $Expected, $Actual)

    if ($Expected -ceq $Actual) {
        Write-Host "OK    $Name"
    }
    else {
        $script:Failed++
        Write-Host "CHYBA $Name - očekáváno '$Expected', je '$Actual'"
    }
}

$table = @'
Name                     Id                        Version       Available     Source
------------------------------------------------------------------------------------
Copilot CLI              GitHub.Copilot            v1.0.98       1.0.129       winget
Battle.net               Blizzard.BattleNet        Unknown       2.0.0.4232    winget
Terminál Windows         Microsoft.WindowsTerminal 1.25.3131.0   1.25.3551.0   winget
Zoom Workplace           Zoom.Zoom.EXE             7.2.5 (51704) 7.3.0 (55624) winget
4 upgrades available.
2 package(s) have version numbers that cannot be determined. Use --include-unknown to see all results.

The following packages have an upgrade available, but require explicit targeting for upgrade:
Name    Id              Version Available Source
------------------------------------------------
Discord Discord.Discord 1.0     1.1       winget
'@
$rows = @(ConvertFrom-WingetUpgradeTable -Text $table)
Assert-Equal 'tabulka: Id včetně druhé tabulky, bez souhrnu' 'GitHub.Copilot,Blizzard.BattleNet,Microsoft.WindowsTerminal,Zoom.Zoom.EXE,Discord.Discord' ($rows.Id -join ',')
Assert-Equal 'tabulka: název s diakritikou' 'Terminál Windows' $rows[2].Name
Assert-Equal 'tabulka: verze s mezerou' '7.2.5 (51704)|7.3.0 (55624)|winget' ('{0}|{1}|{2}' -f $rows[3].CurrentVersion, $rows[3].AvailableVersion, $rows[3].Source)

# Winget zarovnává podle šířky na obrazovce, široký znak zabírá dva sloupce.
$wideTable = @'
Name             Id             Version Available Source
--------------------------------------------------------
腾讯桌面整理     Tencent.Desk   1.0     2.0       winget
Git              Git.Git        2.55    2.56      winget
2 upgrades available.
'@
$wideRows = @(ConvertFrom-WingetUpgradeTable -Text $wideTable)
Assert-Equal 'široké znaky neposunou sloupce ani nezahodí další řádky' '腾讯桌面整理|Tencent.Desk|1.0,Git|Git.Git|2.55' (($wideRows | ForEach-Object { '{0}|{1}|{2}' -f $_.Name, $_.Id, $_.CurrentVersion }) -join ',')

$message = ''
try { $null = ConvertFrom-WingetUpgradeTable -Text ($wideTable -replace '2 upgrades', '3 upgrades') } catch { $message = $_.Exception.Message }
Assert-Equal 'neúplný seznam = výjimka' 'Výstup wingetu se nepodařilo přečíst celý (2 z 3 aplikací).' $message

$listRow = @(ConvertFrom-WingetUpgradeTable -Text "Name   Id            Version Source`r`n------------------------------------`r`nShareX ShareX.ShareX 22.5.0  winget`r`n")
Assert-Equal 'tabulka bez sloupce Available' '22.5.0||winget' ('{0}|{1}|{2}' -f $listRow[0].CurrentVersion, $listRow[0].AvailableVersion, $listRow[0].Source)
Assert-Equal 'žádné aktualizace = prázdný seznam' 0 @(ConvertFrom-WingetUpgradeTable -Text 'No installed package found matching input criteria.').Count

foreach ($unreadable in '', 'Failed when opening source(s)') {
    $message = ''
    try { $null = ConvertFrom-WingetUpgradeTable -Text $unreadable } catch { $message = $_.Exception.Message }
    Assert-Equal "nečitelný výstup '$unreadable' = výjimka" 'Výstup wingetu se nepodařilo přečíst.' $message
}

$running = Resolve-WingetExitCode -ExitCode -1978334975
Assert-Equal 'záporný kód: běžící aplikace' '0x8A150101|False|Aplikace právě běží.' ('{0}|{1}|{2}' -f $running.Hex, $running.Success, $running.Cause)
$restart = Resolve-WingetExitCode -ExitCode -1978334967
Assert-Equal 'restart se počítá jako úspěch' '0x8A150109|True' ('{0}|{1}' -f $restart.Hex, $restart.Success)
Assert-Equal 'zrušené UAC česky' 'Instalace byla zrušena (např. v okně UAC).' (Resolve-WingetExitCode -ExitCode 0x800704C7).Cause
$unknown = Resolve-WingetExitCode -ExitCode -1978335226 -LogText 'Installer failed with exit code: 42'
Assert-Equal 'neznámý kód: text z wingetu a kód instalátoru' $true ($unknown.Cause -match '0x8A150006' -and $unknown.Cause -match '42' -and -not $unknown.Success)

$obs = 'Installer failed with exit code: 6'
Assert-Equal 'kód 6 se vykládá jen u OBS' 'True|False' ('{0}|{1}' -f ((Resolve-WingetExitCode -ExitCode -1978335226 -LogText $obs -Id 'OBSProject.OBSStudio').Cause -eq 'Soubory OBS se právě používají.'), ((Resolve-WingetExitCode -ExitCode -1978335226 -LogText $obs -Id 'A.B').Cause -match 'OBS'))
Assert-Equal 'kód 1603 při odebírání staré verze' $true ((Resolve-WingetExitCode -ExitCode -1978335184 -LogText 'Uninstall failed with exit code: 1603').Cause -match 'správce')

$root = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid())
try {
    'A.B.1.2', 'A.B.v3', 'A.B.Preview.1.2', 'cache' | ForEach-Object { $null = New-Item -ItemType File -Path "$root\$_\x.exe" -Force }
    Remove-WingetInstaller -Id 'A.B' -Root $root
    Assert-Equal 'úklid smaže jen instalátory dané aplikace' 'A.B.Preview.1.2,cache' ((Get-ChildItem $root | Sort-Object Name).Name -join ',')
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}

$log = ''
$phases = foreach ($part in 'Found Git [Git.Git]', 'Downloading https://example.com/git.exe', 'Successfully verified installer hash', 'Starting package install...', 'Successfully installed') {
    $log += "$part`r`n"
    Get-WingetPhase -LogText $log
}
Assert-Equal 'fáze průběhu' 'Starting,Downloading,Verifying,Installing,Finished' ($phases -join ',')

# Regrese: Battle.net bez --location skončí chybou 0x8A15005F. Winget se nahradí uvnitř modulu, nic se nespustí.
$wingetCalls = & (Get-Module Winget) {
    $script:calls = @()
    function script:Get-WingetInstalledVersion { $null }
    function script:Invoke-WingetCommand {
        param([string[]]$Arguments, [string]$OutputPath)
        $script:calls += $Arguments -join ' '
        [PSCustomObject]@{ ExitCode = if ($Arguments -contains '--location') { 0 } else { -1978335137 }; Text = '' }
    }
    $upgrade = Invoke-WingetUpgrade -Id 'A.B' -LogPath 'x' -InstallFolder 'C:\Program Files (x86)\App'
    '{0}|{1}|{2}' -f $script:calls.Count, $upgrade.Success, ($script:calls[-1] -replace '^.*--location ', '')
}
Assert-Equal 'vyžadovaná složka se doplní' '2|True|"C:\Program Files (x86)\App"' $wingetCalls

if ($script:Failed -gt 0) {
    Write-Host "Neprošlo: $script:Failed"
    exit 1
}
Write-Host 'Vše prošlo.'
