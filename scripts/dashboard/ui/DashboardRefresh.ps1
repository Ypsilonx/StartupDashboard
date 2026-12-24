# Obnovení počasí a zpráv na pozadí. Okno zůstává použitelné, i když některý server odpovídá pomalu.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje SideBar.ps1, prvky z WeatherPanel.ps1 a NewsPanel.ps1, bloky z NewsActions.ps1, $statusLabel,
# $refreshAllButton, $config a $location.

$script:DashboardRefresh = @{
    Jobs = @{}      # běžící úlohy podle druhu: 'Weather', 'News'
    Errors = @()    # texty chyb posledního obnovení
    NewsPending = $false    # zdroje se změnily během stahování, zprávy se stáhnou znovu
}

# Jak často se kontroluje, jestli úlohy doběhly (ms).
$script:DashboardRefreshTimer = New-Object System.Windows.Forms.Timer
$script:DashboardRefreshTimer.Interval = 100
$script:DashboardRefreshTimer.Add_Tick({ Update-DashboardRefresh })

<#
.SYNOPSIS
Spustí na pozadí obnovení počasí a zpráv. Běžící obnovení se neopakuje.

.PARAMETER NewsOnly
Obnoví jen zprávy.

.OUTPUTS
System.Void
#>
function Start-DashboardRefresh {
    param(
        [Parameter()]
        [switch]$NewsOnly
    )

    if ($script:DashboardRefresh.Jobs.Count -gt 0) {
        return
    }

    $script:DashboardRefresh.Errors = @()
    $moduleDirectory = Join-Path -Path $PSScriptRoot -ChildPath '..\modules'
    $refreshAllButton.Enabled = $false
    $refreshNewsButton.Enabled = $false
    $statusLabel.Text = if ($NewsOnly) { 'Stav: načítám zprávy...' } else { 'Stav: načítám počasí a zprávy...' }

    if (-not $NewsOnly) {
        $script:DashboardRefresh.Jobs['Weather'] = Start-ThreadJob -ArgumentList $moduleDirectory, $location -ScriptBlock {
            param($moduleDirectory, $location)
            $ErrorActionPreference = 'Stop'
            Import-Module (Join-Path $moduleDirectory 'Weather.psm1')
            Get-WeatherSnapshot -LocationName $location.name -Latitude ([double]$location.latitude) -Longitude ([double]$location.longitude)
        }
    }
    $script:DashboardRefresh.Jobs['News'] = Start-ThreadJob -ArgumentList $moduleDirectory, @($config.newsFeeds | Where-Object { Test-NewsFeedEnabled -Feed $_ }) -ScriptBlock {
        param($moduleDirectory, $feeds)
        $ErrorActionPreference = 'Stop'
        Import-Module (Join-Path $moduleDirectory 'News.psm1')
        Get-NewsFeedItems -Feeds $feeds -MaxItemsPerFeed 6
    }
    $script:DashboardRefreshTimer.Start()
}

<#
.SYNOPSIS
Obsluha časovače: zobrazí výsledek každé úlohy hned, jak doběhne.

.OUTPUTS
System.Void
#>
function Update-DashboardRefresh {
    $refresh = $script:DashboardRefresh
    foreach ($kind in @($refresh.Jobs.Keys)) {
        $job = $refresh.Jobs[$kind]
        if ($job.State -notin 'Completed', 'Failed', 'Stopped') {
            continue
        }

        $refresh.Jobs.Remove($kind)
        try {
            $output = @(Receive-Job -Job $job -ErrorAction Stop)
            if ($kind -eq 'Weather') {
                Show-WeatherSnapshot -Snapshot $output[-1]
                if ($output[-1].Status -ne 'OK') {
                    $refresh.Errors += 'počasí ({0})' -f $output[-1].Status
                }
            }
            else {
                Show-NewsResult -Result $output[-1]
            }
        }
        catch {
            $label = if ($kind -eq 'Weather') { 'počasí' } else { 'zprávy' }
            $refresh.Errors += '{0} ({1})' -f $label, $_.Exception.Message
        }
        Remove-Job -Job $job -Force
    }

    if ($refresh.Jobs.Count -gt 0) {
        return
    }

    $script:DashboardRefreshTimer.Stop()
    $refreshAllButton.Enabled = $true
    $refreshNewsButton.Enabled = $true
    $statusLabel.Text = if ($refresh.Errors.Count -eq 0) {
        'Stav: aktualizováno {0}' -f (Get-Date -Format 'HH:mm:ss')
    }
    else {
        'Stav: nepodařilo se načíst {0}' -f ($refresh.Errors -join ', ')
    }

    if ($refresh.NewsPending) {
        $refresh.NewsPending = $false
        Start-DashboardRefresh -NewsOnly
    }
}

<#
.SYNOPSIS
Promítne změnu zdrojů zpráv: přestaví filtr, zahodí zprávy z vypnutých zdrojů a stáhne nové.

.OUTPUTS
System.Void
#>
function Update-NewsSources {
    Update-NewsSourceFilter
    $script:AllNewsItems = @(Select-EnabledNewsItems -Items $script:AllNewsItems)
    & $saveNewsToCache
    & $renderNewsList

    if ($script:DashboardRefresh.Jobs.Count -gt 0) {
        $script:DashboardRefresh.NewsPending = $true
    }
    else {
        Start-DashboardRefresh -NewsOnly
    }
}

<#
.SYNOPSIS
Vybere zprávy ze zdrojů, které jsou v konfiguraci zapnuté.

.PARAMETER Items
Zprávy.

.OUTPUTS
Zprávy ze zapnutých zdrojů.
#>
function Select-EnabledNewsItems {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Items
    )

    $enabledSources = @($config.newsFeeds | Where-Object { Test-NewsFeedEnabled -Feed $_ } | ForEach-Object { [string]$_.name })
    $Items | Where-Object { $_.Source -in $enabledSources }
}

<#
.SYNOPSIS
Zobrazí a uloží načtené zprávy. Zdroje, které selhaly, si nechají dosavadní zprávy.

.PARAMETER Result
Výsledek Get-NewsFeedItems.

.OUTPUTS
System.Void
#>
function Show-NewsResult {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Result
    )

    # Bez toho by start bez připojení smazal i zprávy uložené z minula.
    $failedSources = @($Result.Errors | ForEach-Object Source)
    $kept = @($script:AllNewsItems | Where-Object { $_.Source -in $failedSources })
    # Zdroje se mohly v Nastavení změnit, zatímco stahování běželo.
    $script:AllNewsItems = @(Select-EnabledNewsItems -Items (@($Result.Items) + $kept) | Sort-Object @{ Expression = { if ($null -eq $_.Published) { [datetime]::MinValue } else { $_.Published } }; Descending = $true })
    if ($Result.Items.Count -gt 0) {
        & $saveNewsToCache
    }
    & $renderNewsList

    if ($failedSources.Count -gt 0) {
        $script:DashboardRefresh.Errors += 'zprávy z {0} ({1})' -f ($failedSources -join ', '), $Result.Errors[0].Message
    }
}

<#
.SYNOPSIS
Zobrazí načtené počasí a předpověď.

.PARAMETER Snapshot
Výsledek Get-WeatherSnapshot.

.OUTPUTS
System.Void
#>
function Show-WeatherSnapshot {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Snapshot
    )

    $current = $Snapshot.Current
    $lblTemp.Text = ('Teplota: {0}' -f $current.Temperature)
    $lblCondition.Text = ('Stav: {0} | Vlhkost: {1} | Oblačnost: {2}' -f $current.Condition, $current.Humidity, $current.CloudCover)
    $lblTime.Text = ('Aktualizace: {0} | Veřejná IP: {1}' -f $current.Time, $Snapshot.PublicIp)

    # $script: je nutné - přiřazení uvnitř funkce by jinak Paint handler neviděl.
    $script:WeatherState = Get-WeatherIconState -WeatherCode $current.WeatherCode
    $weatherCurrentPanel.Invalidate()

    $weatherDetails.Text = @(
        "Lokalita: $($Snapshot.Location)"
        "Pocitová teplota: $($current.Feel)"
        "Rychlost větru: $($current.Wind)"
        "Stanice ČHMÚ: $($Snapshot.Chmi.Station)"
        "Teplota ČHMÚ: $($Snapshot.Chmi.Temperature)"
        "Čas měření ČHMÚ: $($Snapshot.Chmi.LastMeasurement)"
        "Stav ČHMÚ: $($Snapshot.Chmi.Status)"
        "Stav online: $($Snapshot.Status)"
    ) -join [Environment]::NewLine
    $weatherDetails.SelectionStart = 0
    $weatherDetails.SelectionLength = 0

    $forecastGrid.Rows.Clear()
    foreach ($day in $Snapshot.Forecast) {
        $forecastRow = $forecastGrid.Rows[$forecastGrid.Rows.Add()]
        $forecastRow.Cells['Date'].Value = [string]$day.Date
        $forecastRow.Cells['Condition'].Value = [string]$day.Condition
        $forecastRow.Cells['Min'].Value = [string]$day.Min
        $forecastRow.Cells['Max'].Value = [string]$day.Max
        $forecastRow.Cells['RainChance'].Value = [string]$day.RainChance
    }
}

$refreshAllButton.Add_Click({
    Start-DashboardRefresh
    Update-OpenedSidePanels
})
$refreshNewsButton.Add_Click({ Start-DashboardRefresh -NewsOnly })
