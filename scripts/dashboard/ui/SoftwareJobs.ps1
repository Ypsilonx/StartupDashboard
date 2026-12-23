# Práce okna Software na pozadí: načítání seznamu, aktualizace, průběh a oznámení.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.

# Stav přežívá zavření okna: okno je nemodální, takže události nemůžou spoléhat na lokální
# proměnné funkce, která ho vytvořila. Najednou běží nejvýš jedna úloha.
$script:SoftwareState = @{
    Window = $null      # hashtable ovládacích prvků ze Show-SoftwareWindow, nebo $null
    Job = $null
    JobKind = ''        # 'List' nebo 'Upgrade'
    StartedAt = $null
    Upgrade = $null     # položka seznamu, která se právě aktualizuje
    LogPath = ''
    Items = @()         # položky seznamu včetně kontroly
    Results = [ordered]@{}
}

# Jak často se kontroluje průběh úlohy (ms).
$script:SoftwareTimer = New-Object System.Windows.Forms.Timer
$script:SoftwareTimer.Interval = 300
$script:SoftwareTimer.Add_Tick({ Update-SoftwareJob })

$script:SoftwareNotifyIcon = $null

<#
.SYNOPSIS
Zjistí, jestli právě běží aktualizace aplikace.

.OUTPUTS
System.Boolean
#>
function Test-SoftwareUpgradeRunning {
    return $null -ne $script:SoftwareState.Job -and $script:SoftwareState.JobKind -eq 'Upgrade'
}

<#
.SYNOPSIS
Spustí na pozadí načtení aktualizací a jejich kontrol.

.OUTPUTS
System.Void
#>
function Start-SoftwareListJob {
    if ($null -ne $script:SoftwareState.Job) {
        return
    }

    $script:SoftwareState.JobKind = 'List'
    $script:SoftwareState.StartedAt = Get-Date
    $script:SoftwareState.Job = Start-ThreadJob -ArgumentList (Join-Path -Path $PSScriptRoot -ChildPath '..\modules') -ScriptBlock {
        param($moduleDirectory)
        $ErrorActionPreference = 'Stop'
        Import-Module (Join-Path $moduleDirectory 'Winget.psm1'), (Join-Path $moduleDirectory 'WingetChecks.psm1')

        $updatesInfo = Get-AvailableSoftwareUpdates
        $checks = @{}
        $checkError = ''
        try {
            foreach ($check in @(Get-UpgradeCheck -Updates $updatesInfo.Updates)) {
                $checks[$check.Id] = $check
            }
        }
        catch {
            # Seznam je použitelný i bez kontrol, proto se chyba jen ohlásí.
            $checkError = $_.Exception.Message
        }

        [PSCustomObject]@{
            Status = $updatesInfo.Status
            CheckError = $checkError
            Items = @(foreach ($update in $updatesInfo.Updates) {
                [PSCustomObject]@{
                    Id = $update.Id
                    Name = $update.Name
                    CurrentVersion = $update.CurrentVersion
                    AvailableVersion = $update.AvailableVersion
                    Check = $checks[$update.Id]
                }
            })
        }
    }

    Set-SoftwareBusy -Busy $true -Status 'Stav: načítám aktualizace a kontroluji běžící aplikace...'
    $script:SoftwareTimer.Start()
}

<#
.SYNOPSIS
Spustí na pozadí aktualizaci jedné aplikace.

.PARAMETER Item
Položka seznamu ze SoftwareState.Items.

.OUTPUTS
System.Void
#>
function Start-SoftwareUpgradeJob {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Item
    )

    if ($null -ne $script:SoftwareState.Job) {
        return
    }

    $logPath = New-WingetLogPath -Id $Item.Id
    $script:SoftwareState.JobKind = 'Upgrade'
    $script:SoftwareState.StartedAt = Get-Date
    $script:SoftwareState.Upgrade = $Item
    $script:SoftwareState.LogPath = $logPath
    $script:SoftwareState.Job = Start-ThreadJob -ArgumentList (Join-Path -Path $PSScriptRoot -ChildPath '..\modules'), $Item.Id, $logPath -ScriptBlock {
        param($moduleDirectory, $id, $logPath)
        $ErrorActionPreference = 'Stop'
        Import-Module (Join-Path $moduleDirectory 'Winget.psm1')
        Invoke-WingetUpgrade -Id $id -LogPath $logPath
    }

    Set-SoftwareBusy -Busy $true -Status ('Stav: aktualizuji {0}. Můžeš dál pracovat; Windows si může vyžádat potvrzení správce.' -f $Item.Name)
    $script:SoftwareTimer.Start()
}

<#
.SYNOPSIS
Přečte log, do kterého winget ještě může zapisovat.

.PARAMETER Path
Cesta k logu.

.OUTPUTS
System.String - prázdný řetězec, pokud log zatím neexistuje.
#>
function Read-SoftwareLog {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    try {
        $stream = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite, Delete')
        try {
            return [System.IO.StreamReader]::new($stream).ReadToEnd()
        }
        finally {
            $stream.Dispose()
        }
    }
    catch {
        return ''
    }
}

<#
.SYNOPSIS
Popíše průběh aktualizace, např. "2/3 Ověřuji… 0:42".

.OUTPUTS
System.String
#>
function Get-SoftwareProgressText {
    $phaseText = switch (Get-WingetPhase -LogText (Read-SoftwareLog -Path $script:SoftwareState.LogPath)) {
        'Downloading' { '1/3 Stahuji…' }
        'Verifying' { '2/3 Ověřuji…' }
        'Installing' { '3/3 Instaluji…' }
        'Finished' { 'Dokončuji…' }
        default { 'Připravuji…' }
    }
    $elapsed = (Get-Date) - $script:SoftwareState.StartedAt
    return '{0} {1}:{2:00}' -f $phaseText, [int][Math]::Floor($elapsed.TotalMinutes), $elapsed.Seconds
}

<#
.SYNOPSIS
Obsluha časovače: ukáže průběh a po doběhnutí úlohy zpracuje výsledek.

.OUTPUTS
System.Void
#>
function Update-SoftwareJob {
    $state = $script:SoftwareState
    if ($null -eq $state.Job) {
        $script:SoftwareTimer.Stop()
        return
    }

    if ($state.Job.State -notin 'Completed', 'Failed', 'Stopped') {
        if ($state.JobKind -eq 'Upgrade') {
            Set-SoftwareRowResult -Id $state.Upgrade.Id -Text (Get-SoftwareProgressText)
        }
        return
    }

    $script:SoftwareTimer.Stop()
    $jobKind = $state.JobKind
    $output = $null
    $errorText = ''
    try {
        $output = Receive-Job -Job $state.Job -ErrorAction Stop | Select-Object -Last 1
    }
    catch {
        $errorText = $_.Exception.Message
    }
    Remove-Job -Job $state.Job -Force
    $state.Job = $null
    $state.JobKind = ''

    if ($jobKind -eq 'List') {
        Complete-SoftwareList -Output $output -ErrorText $errorText
    }
    else {
        Complete-SoftwareUpgrade -Output $output -ErrorText $errorText
    }
}

<#
.SYNOPSIS
Zobrazí načtený seznam aktualizací.

.PARAMETER Output
Výstup úlohy ze Start-SoftwareListJob, nebo $null při chybě.

.PARAMETER ErrorText
Text chyby úlohy.

.OUTPUTS
System.Void
#>
function Complete-SoftwareList {
    param(
        [Parameter()]
        [object]$Output,

        [Parameter()]
        [string]$ErrorText
    )

    if ($null -eq $Output) {
        # Poslední známý seznam zůstává, chyba ho nemá smazat.
        Set-SoftwareBusy -Busy $false -Status ('Stav: chyba při načítání software - {0}' -f $ErrorText)
        return
    }

    $script:SoftwareState.Items = @($Output.Items)
    $status = if ($Output.Items.Count -gt 0) { 'Stav: nalezeno {0} aktualizací' -f $Output.Items.Count } else { 'Stav: {0}' -f $Output.Status }
    if ($Output.CheckError -ne '') {
        $status += ' (kontroly selhaly: {0})' -f $Output.CheckError
    }
    Update-SoftwareGrid
    Set-SoftwareBusy -Busy $false -Status $status
}

<#
.SYNOPSIS
Uloží výsledek aktualizace, oznámí ho a obnoví seznam.

.PARAMETER Output
Výsledek Invoke-WingetUpgrade, nebo $null při chybě.

.PARAMETER ErrorText
Text chyby úlohy.

.OUTPUTS
System.Void
#>
function Complete-SoftwareUpgrade {
    param(
        [Parameter()]
        [object]$Output,

        [Parameter()]
        [string]$ErrorText
    )

    $item = $script:SoftwareState.Upgrade
    $script:SoftwareState.Upgrade = $null

    if ($null -eq $Output) {
        $kind = 'Error'
        $text = 'Aktualizaci se nepodařilo spustit: {0}' -f $ErrorText
    }
    elseif ($Output.Success -and $Output.ExitCode -eq 0 -and $Output.VersionChanged -ne $false) {
        $kind = 'Success'
        $text = 'Aktualizováno na {0}' -f $item.AvailableVersion
    }
    else {
        # Čekající restart nebo nezměněná verze není chyba, ale ani hotovo.
        $kind = if ($Output.Success) { 'Warning' } else { 'Error' }
        $text = ('{0} {1}' -f $Output.Cause, $Output.NextStep).Trim()
    }

    $script:SoftwareState.Results[$item.Id] = [PSCustomObject]@{
        Item = $item
        Kind = $kind
        Text = $text
        LogPath = $script:SoftwareState.LogPath
    }

    Update-SoftwareGrid
    Set-SoftwareBusy -Busy $false -Status ('Stav: {0} - {1}' -f $item.Name, $text)
    Show-SoftwareNotification -Title $item.Name -Text $text -Kind $kind
    if ($null -ne $script:SoftwareState.Window) {
        Start-SoftwareListJob
    }
}

<#
.SYNOPSIS
Zobrazí oznámení Windows o výsledku aktualizace.

.PARAMETER Title
Nadpis (název aplikace).

.PARAMETER Text
Text oznámení.

.PARAMETER Kind
'Success', 'Warning' nebo 'Error'.

.OUTPUTS
System.Void
#>
function Show-SoftwareNotification {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,

        [Parameter(Mandatory = $true)]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [string]$Kind
    )

    # Oznámení potřebuje ikonu v liště; ta zůstane do dalšího oznámení nebo zavření dashboardu,
    # protože jejím okamžitým odebráním by zmizelo i samotné oznámení.
    Remove-SoftwareNotification
    $script:SoftwareNotifyIcon = New-Object System.Windows.Forms.NotifyIcon
    $script:SoftwareNotifyIcon.Icon = [System.Drawing.SystemIcons]::Information
    $script:SoftwareNotifyIcon.Text = 'Startup dashboard'
    $script:SoftwareNotifyIcon.Visible = $true
    $icon = switch ($Kind) {
        'Success' { [System.Windows.Forms.ToolTipIcon]::Info }
        'Warning' { [System.Windows.Forms.ToolTipIcon]::Warning }
        default { [System.Windows.Forms.ToolTipIcon]::Error }
    }
    $script:SoftwareNotifyIcon.ShowBalloonTip(10000, $Title, $Text, $icon)
}

<#
.SYNOPSIS
Odebere ikonu oznámení z lišty.

.OUTPUTS
System.Void
#>
function Remove-SoftwareNotification {
    if ($null -ne $script:SoftwareNotifyIcon) {
        $script:SoftwareNotifyIcon.Dispose()
        $script:SoftwareNotifyIcon = $null
    }
}
