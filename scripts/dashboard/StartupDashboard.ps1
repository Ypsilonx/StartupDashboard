Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Spustí hlavní dashboard s počasím, zprávami a přístupem k systému a softwaru.
#>

foreach ($moduleName in @('Config', 'Weather', 'News', 'Winget')) {
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath "modules\$moduleName.psm1") -Force
}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# UI soubory se načítají přes dot-sourcing, protože obsluha událostí sdílí proměnné ($form,
# $statusLabel, $script:Palette...). Na pořadí záleží: panely používají prvky vytvořené dřív.
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\Theme.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SoftwareJobs.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SoftwareUpgradeFlow.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\SoftwareWindow.ps1')

$localConfigPath = Join-Path -Path $PSScriptRoot -ChildPath 'DashboardConfig.local.json'
if (Test-Path -LiteralPath $localConfigPath) {
    $config = Get-DashboardConfig -ConfigPath $localConfigPath
    $script:ActiveConfigPath = $localConfigPath
}
else {
    $config = Get-DashboardConfig
    $script:ActiveConfigPath = Join-Path -Path $PSScriptRoot -ChildPath 'DashboardConfig.json'
}
$location = $config.location
$newsCachePath = Join-Path -Path $PSScriptRoot -ChildPath 'NewsCache.json'

# Světlý/tmavý motiv se při startu odvodí z aktuálního nastavení Windows (Nastavení > Barvy) -
# pokud tam máš nastavené automatické přepínání v určitou hodinu, dashboard to při každém
# spuštění zohlední bez vlastního časovače. Ručně jde přepnout tlačítkem ☀/☾ v hlavičce.
$script:CurrentThemeMode = Get-SystemThemePreference
$script:Palette = Get-DashboardThemePalette -Mode $script:CurrentThemeMode

# Průhlednost okna (0.0 = neviditelné, 1.0 = plně neprůhledné) - uprav podle vlastního vkusu.
$dashboardOpacity = 0.94

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Můj startup dashboard'
$form.StartPosition = 'CenterScreen'
# Bez systémového rámečku (žádný titulek/okraj OS) - vlastní hlavička, tažení a ovládací
# tlačítka se řeší níž na $headerPanel; okno proto má i pevnou velikost (bez resize úchytů).
$form.FormBorderStyle = 'None'
$form.Size = New-Object System.Drawing.Size(1260, 780)
$form.BackColor = $script:Palette.FormBack
$form.AutoScaleMode = 'Dpi'
$form.Opacity = $dashboardOpacity

$mainPanel = New-Object System.Windows.Forms.Panel
$mainPanel.Dock = 'Fill'
$mainPanel.Padding = New-Object System.Windows.Forms.Padding(14)
$mainPanel.BackColor = $script:Palette.FormBack

. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\Header.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\QuickApps.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\WeatherPanel.ps1')
. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\NewsPanel.ps1')

$bodyLayout = New-Object System.Windows.Forms.TableLayoutPanel
$bodyLayout.Dock = 'Fill'
$bodyLayout.BackColor = [System.Drawing.Color]::Transparent
$bodyLayout.ColumnCount = 2
$bodyLayout.RowCount = 1
$bodyLayout.Padding = New-Object System.Windows.Forms.Padding(0, 10, 0, 10)
[void]$bodyLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 44)))
[void]$bodyLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 56)))

[void]$bodyLayout.Controls.Add($weatherGroup, 0, 0)
[void]$bodyLayout.Controls.Add($newsGroup, 1, 0)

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

. (Join-Path -Path $PSScriptRoot -ChildPath 'ui\NewsActions.ps1')

$refreshWeatherAndNews = {
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $statusLabel.Text = 'Stav: načítám počasí a zprávy...'
    $weatherLoadError = $null
    $newsLoadError = $null

    try {
        try {
            $snapshot = Get-WeatherSnapshot -LocationName $location.name -Latitude ([double]$location.latitude) -Longitude ([double]$location.longitude)
            $current = $snapshot.Current

            $lblTemp.Text = ('Teplota: {0}' -f $current.Temperature)
            $lblCondition.Text = ('Stav: {0} | Vlhkost: {1} | Oblačnost: {2}' -f $current.Condition, $current.Humidity, $current.CloudCover)
            $lblTime.Text = ('Aktualizace: {0} | Veřejná IP: {1}' -f $current.Time, $snapshot.PublicIp)

            # $script: je nutné - přiřazení uvnitř scriptblocku by jinak Paint handler neviděl.
            $script:WeatherState = Get-WeatherIconState -WeatherCode $current.WeatherCode
            $weatherCurrentPanel.Invalidate()

            $weatherDetails.Text = @(
                "Lokalita: $($snapshot.Location)"
                "Pocitová teplota: $($current.Feel)"
                "Rychlost větru: $($current.Wind)"
                "Stanice ČHMÚ: $($snapshot.Chmi.Station)"
                "Teplota ČHMÚ: $($snapshot.Chmi.Temperature)"
                "Čas měření ČHMÚ: $($snapshot.Chmi.LastMeasurement)"
                "Stav ČHMÚ: $($snapshot.Chmi.Status)"
                "Stav online: $($snapshot.Status)"
            ) -join [Environment]::NewLine
            $weatherDetails.SelectionStart = 0
            $weatherDetails.SelectionLength = 0

            $forecastGrid.Rows.Clear()
            foreach ($day in $snapshot.Forecast) {
                $forecastRowIndex = $forecastGrid.Rows.Add()
                $forecastRow = $forecastGrid.Rows[$forecastRowIndex]
                $forecastRow.Cells['Date'].Value = [string]$day.Date
                $forecastRow.Cells['Condition'].Value = [string]$day.Condition
                $forecastRow.Cells['Min'].Value = [string]$day.Min
                $forecastRow.Cells['Max'].Value = [string]$day.Max
                $forecastRow.Cells['RainChance'].Value = [string]$day.RainChance
            }
        }
        catch {
            $weatherLoadError = $_.Exception.Message
        }

        $newsLoadError = & $refreshNewsFromInternet

        if ($null -eq $weatherLoadError -and $null -eq $newsLoadError) {
            $statusLabel.Text = ('Stav: dashboard aktualizován {0}' -f (Get-Date -Format 'HH:mm:ss'))
        }
        elseif ($null -ne $weatherLoadError -and $null -eq $newsLoadError) {
            $statusLabel.Text = ('Stav: chyba počasí ({0}), zprávy načteny' -f $weatherLoadError)
        }
        elseif ($null -eq $weatherLoadError -and $null -ne $newsLoadError) {
            $statusLabel.Text = ('Stav: chyba zpráv ({0}), počasí načteno' -f $newsLoadError)
        }
        else {
            $statusLabel.Text = ('Stav: chyba počasí ({0}) i zpráv ({1})' -f $weatherLoadError, $newsLoadError)
        }
    }
    finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
}

$openSystemButton.Add_Click({ Start-Process 'ms-settings:about' })
$openSoftwareButton.Add_Click({ Show-SoftwareWindow })
$refreshAllButton.Add_Click($refreshWeatherAndNews)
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
$form.Add_FormClosed({ Remove-SoftwareNotification })

& $applyDashboardTheme

$form.Add_Shown({
    $loadedFromCache = & $loadNewsFromCache
    if ($loadedFromCache) {
        & $renderNewsList
        $statusLabel.Text = 'Stav: načtena lokální cache zpráv, aktualizuji online data...'
    }

    & $refreshWeatherAndNews
})

[void]$form.ShowDialog()
