Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Načte konfiguraci dashboardu ze souboru JSON.

.PARAMETER ConfigPath
Volitelná cesta ke konfiguraci. Pokud není zadaná, použije se DashboardConfig.json ve složce dashboardu.

.OUTPUTS
System.Collections.Hashtable
#>
function Get-DashboardConfig {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$ConfigPath = (Join-Path -Path $PSScriptRoot -ChildPath '..\DashboardConfig.json')
    )

    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        throw "Konfigurační soubor neexistuje: $ConfigPath"
    }

    $content = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8
    $parsed = $content | ConvertFrom-Json

    $cfg = @{}
    foreach ($property in $parsed.PSObject.Properties) {
        $cfg[$property.Name] = $property.Value
    }

    if (-not $cfg.ContainsKey('location')) {
        throw 'V konfiguraci chybí sekce location.'
    }

    if (-not $cfg.ContainsKey('newsFeeds')) {
        $cfg['newsFeeds'] = @()
    }

    if (-not $cfg.ContainsKey('quickApps')) {
        $cfg['quickApps'] = @()
    }

    return $cfg
}

<#
.SYNOPSIS
Uloží konfiguraci dashboardu do souboru JSON.

.PARAMETER Config
Hashtable konfigurace (typicky výsledek Get-DashboardConfig se změnou).

.PARAMETER ConfigPath
Volitelná cesta ke konfiguraci. Pokud není zadaná, použije se DashboardConfig.json ve složce dashboardu.

.OUTPUTS
System.Void
#>
function Save-DashboardConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Config,

        [Parameter()]
        [string]$ConfigPath = (Join-Path -Path $PSScriptRoot -ChildPath '..\DashboardConfig.json')
    )

    $json = $Config | ConvertTo-Json -Depth 5
    # Zápis vedle a výměna najednou: přerušený zápis nesmí nechat prázdnou konfiguraci.
    $fullPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
    $temporaryPath = "$fullPath.tmp"
    Set-Content -LiteralPath $temporaryPath -Value $json -Encoding UTF8
    [System.IO.File]::Move($temporaryPath, $fullPath, $true)
}

<#
.SYNOPSIS
Přečte z konfigurace volby z okna Nastavení a doplní výchozí hodnoty.

.PARAMETER Config
Hashtable z Get-DashboardConfig.

.OUTPUTS
System.Collections.Hashtable s klíči Theme ('System', 'Light', 'Dark'),
Monitor ('Primary' nebo název zařízení Windows) a LockPosition.
Chybějící nebo neplatná hodnota se nahradí výchozí.
#>
function Get-DashboardSettings {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Config
    )

    $settings = @{ Theme = 'System'; Monitor = 'Primary'; LockPosition = $false }
    $saved = $Config['settings']
    if ($null -eq $saved) {
        return $settings
    }

    if ($saved.PSObject.Properties['theme'] -and $saved.theme -in 'System', 'Light', 'Dark') {
        $settings.Theme = [string]$saved.theme
    }
    if ($saved.PSObject.Properties['monitor'] -and -not [string]::IsNullOrWhiteSpace($saved.monitor)) {
        $settings.Monitor = [string]$saved.monitor
    }
    if ($saved.PSObject.Properties['lockPosition']) {
        $settings.LockPosition = $saved.lockPosition -eq $true
    }
    return $settings
}

Export-ModuleMember -Function Get-DashboardConfig, Save-DashboardConfig, Get-DashboardSettings
