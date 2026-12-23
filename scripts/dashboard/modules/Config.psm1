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
    Set-Content -LiteralPath $ConfigPath -Value $json -Encoding UTF8
}

<#
.SYNOPSIS
Přečte z konfigurace vzhled dashboardu a doplní výchozí hodnoty.

.PARAMETER Config
Hashtable z Get-DashboardConfig.

.OUTPUTS
System.Collections.Hashtable s klíči Theme ('System', 'Light', 'Dark') a Opacity (0.5 až 1).
Chybějící nebo neplatná hodnota se nahradí výchozí.
#>
function Get-DashboardSettings {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Config
    )

    $settings = @{ Theme = 'System'; Opacity = 0.94 }
    $saved = $Config['settings']
    if ($null -eq $saved) {
        return $settings
    }

    if ($saved.PSObject.Properties['theme'] -and $saved.theme -in 'System', 'Light', 'Dark') {
        $settings.Theme = [string]$saved.theme
    }
    $opacity = if ($saved.PSObject.Properties['opacity']) { $saved.opacity -as [double] } else { $null }
    if ($null -ne $opacity) {
        $settings.Opacity = [Math]::Clamp($opacity, 0.5, 1.0)
    }
    return $settings
}

Export-ModuleMember -Function Get-DashboardConfig, Save-DashboardConfig, Get-DashboardSettings
