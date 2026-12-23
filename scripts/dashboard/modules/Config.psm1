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

Export-ModuleMember -Function Get-DashboardConfig, Save-DashboardConfig
