Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Spustí hlavní dashboard s počasím, zprávami a přístupem k systému a softwaru.
#>

foreach ($moduleName in @('Config', 'Autostart', 'Weather', 'News', 'Winget')) {
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath "modules\$moduleName.psm1") -Force
}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# UI soubory se načítají přes dot-sourcing, protože obsluha událostí sdílí proměnné ($form,
# $statusLabel, $script:Palette...). Na pořadí záleží: panely používají prvky vytvořené dřív.
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\Theme.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\WindowPosition.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\BackgroundJob.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\ImageTiles.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SettingsWindow.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SoftwareJobs.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SoftwareUpgradeFlow.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SoftwareWindow.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SoftwareHidden.ps1')

$localConfigPath = Join-Path -Path $PSScriptRoot -ChildPath 'DashboardConfig.local.json'
try {
    if (Test-Path -LiteralPath $localConfigPath) {
        $config = Get-DashboardConfig -ConfigPath $localConfigPath
        $script:ActiveConfigPath = $localConfigPath
    }
    else {
        $config = Get-DashboardConfig
        $script:ActiveConfigPath = Join-Path -Path $PSScriptRoot -ChildPath 'DashboardConfig.json'
    }
}
catch {
    # Dashboard běží bez konzole, chybu by jinak nikdo neviděl.
    [System.Windows.Forms.MessageBox]::Show(
        ("Konfiguraci se nepodařilo načíst.`n`n{0}" -f $_.Exception.Message),
        'Startup dashboard',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    throw
}
$location = $config.location
$newsCachePath = Join-Path -Path $PSScriptRoot -ChildPath 'NewsCache.json'

# Uložené volby z okna Nastavení. Motiv "Podle Windows" se vyhodnotí při startu, takže zohlední
# i automatické přepínání motivu ve Windows bez vlastního časovače.
$script:Settings = Get-DashboardSettings -Config $config
$script:CurrentThemeMode = Resolve-ThemeMode -Theme $script:Settings.Theme
$script:Palette = Get-DashboardThemePalette -Mode $script:CurrentThemeMode

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Můj startup dashboard'
$form.StartPosition = 'Manual'
# Bez systémového rámečku (žádný titulek/okraj OS) - vlastní hlavička, tažení a ovládací
# tlačítka se řeší níž na $headerPanel; okno proto má i pevnou velikost (bez resize úchytů).
$form.FormBorderStyle = 'None'
$form.Size = New-Object System.Drawing.Size(1260, 780)
$form.BackColor = $script:Palette.FormBack
$form.AutoScaleMode = 'Dpi'

$mainPanel = New-Object System.Windows.Forms.Panel
$mainPanel.Dock = 'Fill'
$mainPanel.Padding = New-Object System.Windows.Forms.Padding(14)
$mainPanel.BackColor = $script:Palette.FormBack

. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\Header.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SideBar.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\WeatherPanel.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\panels\NewsPanel.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\panels\AppsPanel.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\panels\GamesPanel.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\panels\MediaPanel.ps1')

$bodyLayout = New-Object System.Windows.Forms.TableLayoutPanel
$bodyLayout.Dock = 'Fill'
$bodyLayout.BackColor = [System.Drawing.Color]::Transparent
$bodyLayout.ColumnCount = 3
$bodyLayout.RowCount = 1
$bodyLayout.Padding = New-Object System.Windows.Forms.Padding(0, 10, 0, 10)
[void]$bodyLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 44)))
[void]$bodyLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 56)))
[void]$bodyLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, $script:SideBarWidth)))

[void]$bodyLayout.Controls.Add($weatherGroup, 0, 0)
[void]$bodyLayout.Controls.Add($sidePanelHost, 1, 0)
[void]$bodyLayout.Controls.Add($sideBar, 2, 0)

# Pořadí volání určuje pořadí ikon. První panel se otevře po startu.
Add-SidePanel -Id 'News' -Title 'Zprávy' -Icon ([string][char]0xE12A) -Control $newsGroup
Add-SidePanel -Id 'Apps' -Title 'Aplikace' -Icon ([string][char]0xF0E2) -Control $appsGroup
Add-SidePanel -Id 'Games' -Title 'Hry' -Icon ([string][char]0xE7FC) -Control $gamesGroup -Load { Start-GamesLoad }
Add-SidePanel -Id 'Media' -Title 'Fotky a videa' -Icon ([string][char]0xEB9F) -Control $mediaGroup -Load { Start-MediaLoad }
Show-SidePanel -Id 'News'

$bottomPanel = New-Object System.Windows.Forms.Panel
$bottomPanel.Dock = 'Bottom'
$bottomPanel.BackColor = [System.Drawing.Color]::Transparent
$bottomPanel.Height = 78

$openSystemButton = New-Object System.Windows.Forms.Button
$openSystemButton.Text = 'Systém'
$openSystemButton.Location = New-Object System.Drawing.Point(2, 38)
$openSystemButton.Size = New-Object System.Drawing.Size(120, 32)
$openSystemButton.BackColor = $script:Palette.ButtonBack
$openSystemButton.ForeColor = $script:Palette.ButtonText

$openSoftwareButton = New-Object System.Windows.Forms.Button
$openSoftwareButton.Text = 'Software'
$openSoftwareButton.Location = New-Object System.Drawing.Point(132, 38)
$openSoftwareButton.Size = New-Object System.Drawing.Size(120, 32)
$openSoftwareButton.BackColor = $script:Palette.ButtonBack
$openSoftwareButton.ForeColor = $script:Palette.ButtonText

$refreshAllButton = New-Object System.Windows.Forms.Button
$refreshAllButton.Text = 'Obnovit dashboard'
$refreshAllButton.Location = New-Object System.Drawing.Point(262, 38)
$refreshAllButton.Size = New-Object System.Drawing.Size(150, 32)
$refreshAllButton.BackColor = $script:Palette.ButtonBack
$refreshAllButton.ForeColor = $script:Palette.ButtonText

$closeButton = New-Object System.Windows.Forms.Button
$closeButton.Text = 'Zavřít'
$closeButton.Anchor = 'Top,Right'
$closeButton.Size = New-Object System.Drawing.Size(110, 32)
# Pozice se počítá z aktuální šířky panelu, od které pak Anchor drží odstup od pravého okraje.
$closeButton.Location = New-Object System.Drawing.Point(($bottomPanel.Width - $closeButton.Width - 2), 38)
$closeButton.BackColor = $script:Palette.ButtonBack
$closeButton.ForeColor = $script:Palette.ButtonText

[void]$bottomPanel.Controls.Add($openSystemButton)
[void]$bottomPanel.Controls.Add($openSoftwareButton)
[void]$bottomPanel.Controls.Add($refreshAllButton)
[void]$bottomPanel.Controls.Add($closeButton)

[void]$mainPanel.Controls.Add($bodyLayout)
[void]$mainPanel.Controls.Add($bottomPanel)
[void]$mainPanel.Controls.Add($headerPanel)
[void]$form.Controls.Add($mainPanel)

. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\panels\NewsActions.ps1')

. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\DashboardRefresh.ps1')

$openSystemButton.Add_Click({ Start-Process 'ms-settings:about' })
$openSoftwareButton.Add_Click({ Show-SoftwareWindow })
$closeButton.Add_Click({ $form.Close() })

$form.Add_FormClosing({
    param($sender, $e)
    if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing -and (Test-SoftwareUpgradeRunning)) {
        $question = if ($script:SoftwareState.JobKind -eq 'Close') {
            "Právě se zavírá {0}, aby se mohla aktualizovat.`n`nKdyž zavřeš dashboard, aktualizace se už nespustí. Zavřít?"
        }
        else {
            "Právě se aktualizuje {0}.`n`nInstalace doběhne i po zavření dashboardu, ale výsledek neuvidíš. Zavřít?"
        }
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $sender,
            ($question -f $script:SoftwareState.Upgrade.Name),
            'Dashboard',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        $e.Cancel = $answer -ne [System.Windows.Forms.DialogResult]::Yes
    }
})
$form.Add_FormClosed({
    $script:DashboardRefreshTimer.Stop()
    Stop-BackgroundJobs
    Remove-SoftwareNotification
})

& $applyDashboardTheme

$form.Add_Shown({
    if (& $loadNewsFromCache) {
        & $renderNewsList
    }
    Start-DashboardRefresh
})

Move-DashboardToMonitor -Monitor $script:Settings.Monitor
[void]$form.ShowDialog()
