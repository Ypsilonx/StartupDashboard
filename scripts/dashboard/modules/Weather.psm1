Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Převede weather code z Open-Meteo na lidský popis.

.PARAMETER Code
Kód počasí z Open-Meteo API.

.OUTPUTS
System.String
#>
function Convert-WeatherCodeToText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [int]$Code
    )

    switch ($Code) {
        0 { 'Jasno' }
        1 { 'Převážně jasno' }
        2 { 'Polojasno' }
        3 { 'Zataženo' }
        45 { 'Mlha' }
        48 { 'Namrzající mlha' }
        51 { 'Slabé mrholení' }
        53 { 'Mrholení' }
        55 { 'Husté mrholení' }
        61 { 'Slabý déšť' }
        63 { 'Déšť' }
        65 { 'Silný déšť' }
        66 { 'Slabý mrznoucí déšť' }
        67 { 'Mrznoucí déšť' }
        71 { 'Slabé sněžení' }
        73 { 'Sněžení' }
        75 { 'Silné sněžení' }
        77 { 'Sněhová zrna' }
        80 { 'Přeháňky' }
        81 { 'Dešťové přeháňky' }
        82 { 'Silné přeháňky' }
        85 { 'Sněhové přeháňky' }
        86 { 'Silné sněhové přeháňky' }
        95 { 'Bouřka' }
        96 { 'Bouřka s kroupami' }
        99 { 'Silná bouřka s kroupami' }
        default { 'Neznámý stav' }
    }
}

<#
.SYNOPSIS
Normalizuje text pro porovnávání bez diakritiky.

.PARAMETER InputText
Vstupní text.

.OUTPUTS
System.String
#>
function Normalize-TextForMatch {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$InputText
    )

    $normalized = $InputText.Normalize([Text.NormalizationForm]::FormD)
    $chars = New-Object System.Collections.Generic.List[char]

    foreach ($ch in $normalized.ToCharArray()) {
        $category = [Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch)
        if ($category -ne [Globalization.UnicodeCategory]::NonSpacingMark) {
            [void]$chars.Add($ch)
        }
    }

    return (-join $chars).ToLowerInvariant()
}

<#
.SYNOPSIS
Načte aktuální teplotu ze zdroje ČHMÚ pro lokalitu.

.PARAMETER LocationName
Název lokality, pro kterou se má dohledat stanice.

.OUTPUTS
System.Collections.Hashtable
#>
function Get-ChmiCurrentWeather {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$LocationName
    )

    $result = [ordered]@{
        Source = 'ČHMÚ'
        Location = $LocationName
        Station = 'N/A'
        Temperature = 'N/A'
        LastMeasurement = 'N/A'
        Status = 'N/A'
    }

    try {
        $initUrl = 'https://data-provider.chmi.cz/api/map/init/aktualni-pocasi.aktualni-teplota'
        $initData = Invoke-RestMethod -Uri $initUrl -Method Get -TimeoutSec 10

        $vectorLayer = $initData.layers | Where-Object { $_.id -eq 'layer_vector' } | Select-Object -First 1
        if ($null -eq $vectorLayer -or $vectorLayer.dataParts.Count -eq 0) {
            $result.Status = 'Nenalezena vrstva stanic'
            return $result
        }

        $lastRef = $vectorLayer.dataParts[-1].dataRef
        $dataUrl = '{0}{1}' -f $vectorLayer.dataRefBase, $lastRef
        $stationData = Invoke-RestMethod -Uri $dataUrl -Method Get -TimeoutSec 10

        $target = Normalize-TextForMatch -InputText $LocationName

        $feature = $stationData.features |
            Where-Object { (Normalize-TextForMatch -InputText $_.properties.name) -eq $target } |
            Select-Object -First 1

        if ($null -eq $feature) {
            $feature = $stationData.features |
                Where-Object { (Normalize-TextForMatch -InputText $_.properties.name) -like ('*{0}*' -f $target) } |
                Select-Object -First 1
        }

        if ($null -eq $feature) {
            $result.Status = 'Lokalita nebyla nalezena v datech ČHMÚ'
            return $result
        }

        $measurementUtc = Get-Date $feature.properties.lastMeasurement
        $measurementLocal = [TimeZoneInfo]::ConvertTimeFromUtc($measurementUtc.ToUniversalTime(), [TimeZoneInfo]::Local)

        $result.Station = [string]$feature.properties.name
        $result.Temperature = ('{0} {1}' -f $feature.properties.value, $feature.properties.unit)
        $result.LastMeasurement = $measurementLocal.ToString('dd.MM.yyyy HH:mm:ss')
        $result.Status = 'OK'
        return $result
    }
    catch {
        $result.Status = ('Chyba: {0}' -f $_.Exception.Message)
        return $result
    }
}

<#
.SYNOPSIS
Načte aktuální počasí a sedmidenní předpověď.

.PARAMETER LocationName
Název lokality pro data ČHMÚ.

.PARAMETER Latitude
Zeměpisná šířka lokality.

.PARAMETER Longitude
Zeměpisná délka lokality.

.OUTPUTS
System.Collections.Hashtable
#>
function Get-WeatherSnapshot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$LocationName,

        [Parameter(Mandatory = $true)]
        [double]$Latitude,

        [Parameter(Mandatory = $true)]
        [double]$Longitude
    )

    $snapshot = [ordered]@{
        Location = $LocationName
        PublicIp = 'N/A'
        Current = $null
        Forecast = @()
        Chmi = $null
        Status = 'OK'
    }

    try {
        $ipResponse = Invoke-RestMethod -Uri 'https://api.ipify.org?format=json' -Method Get -TimeoutSec 5
        if ($ipResponse.ip) {
            $snapshot.PublicIp = [string]$ipResponse.ip
        }
    }
    catch {
        $snapshot.Status = 'Částečná chyba online dotazu'
    }

    try {
        $query = @(
            'https://api.open-meteo.com/v1/forecast?'
            "latitude=$Latitude"
            "longitude=$Longitude"
            'current=temperature_2m,relative_humidity_2m,cloud_cover,apparent_temperature,wind_speed_10m,weather_code'
            'daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max'
            'forecast_days=8'
            'timezone=Europe%2FPrague'
        ) -join '&'

        $meteo = Invoke-RestMethod -Uri $query -Method Get -TimeoutSec 10

        $snapshot.Current = [ordered]@{
            Temperature = ('{0:N1} °C' -f [double]$meteo.current.temperature_2m)
            Feel = ('{0:N1} °C' -f [double]$meteo.current.apparent_temperature)
            Humidity = ('{0} %' -f [int]$meteo.current.relative_humidity_2m)
            CloudCover = ('{0} %' -f [int]$meteo.current.cloud_cover)
            Wind = ('{0:N1} km/h' -f [double]$meteo.current.wind_speed_10m)
            Condition = Convert-WeatherCodeToText -Code ([int]$meteo.current.weather_code)
            WeatherCode = [int]$meteo.current.weather_code
            Time = (Get-Date $meteo.current.time).ToString('dd.MM.yyyy HH:mm')
        }

        $forecast = @()
        for ($i = 1; $i -le 7; $i++) {
            $forecast += [PSCustomObject]@{
                Date = (Get-Date $meteo.daily.time[$i]).ToString('ddd dd.MM.')
                Condition = Convert-WeatherCodeToText -Code ([int]$meteo.daily.weather_code[$i])
                Min = ('{0:N1} °C' -f [double]$meteo.daily.temperature_2m_min[$i])
                Max = ('{0:N1} °C' -f [double]$meteo.daily.temperature_2m_max[$i])
                RainChance = ('{0} %' -f [int]$meteo.daily.precipitation_probability_max[$i])
            }
        }

        $snapshot.Forecast = $forecast
    }
    catch {
        $snapshot.Status = 'Chyba načítání předpovědi'
        $snapshot.Current = [ordered]@{
            Temperature = 'N/A'
            Feel = 'N/A'
            Humidity = 'N/A'
            CloudCover = 'N/A'
            Wind = 'N/A'
            Condition = 'N/A'
            WeatherCode = -1
            Time = 'N/A'
        }
        $snapshot.Forecast = @()
    }

    $snapshot.Chmi = Get-ChmiCurrentWeather -LocationName $LocationName
    return $snapshot
}

Export-ModuleMember -Function Get-WeatherSnapshot
