Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Načte dostupné aktualizace aplikací pomocí wingetu.

.OUTPUTS
System.Collections.Hashtable
#>
function Get-AvailableSoftwareUpdates {
    [CmdletBinding()]
    param()

    $wingetCmd = Get-Command winget -ErrorAction SilentlyContinue
    if ($null -eq $wingetCmd) {
        return [ordered]@{
            Status = 'winget není dostupný'
            Updates = @()
            RawOutput = 'Příkaz winget nebyl nalezen.'
        }
    }

    try {
        $raw = (winget upgrade --accept-source-agreements --disable-interactivity | Out-String)
    }
    catch {
        return [ordered]@{
            Status = ('Chyba wingetu: {0}' -f $_.Exception.Message)
            Updates = @()
            RawOutput = ''
        }
    }

    $updates = New-Object System.Collections.Generic.List[object]
    $lines = $raw -split "`r?`n"

    # Winget zarovnává sloupce na pevnou šířku znaků (ne vždy 2+ mezerami mezi sloupci),
    # proto se pozice sloupců zjišťují z hlavičky a data se z nich vyřezávají jako substring,
    # aby parsování nezáviselo na počtu mezer mezi hodnotami (např. "v1.0.74 v1.0.75").
    $headerIndex = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^Name\s+Id\s+Version\s+Available\s+Source\s*$') {
            $headerIndex = $i
            break
        }
    }

    if ($headerIndex -ge 0) {
        $header = $lines[$headerIndex]
        $nameStart = $header.IndexOf('Name')
        $idStart = $header.IndexOf('Id')
        $versionStart = $header.IndexOf('Version')
        $availableStart = $header.IndexOf('Available')
        $sourceStart = $header.IndexOf('Source')

        for ($i = $headerIndex + 2; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            if ([string]::IsNullOrWhiteSpace($line)) {
                break
            }
            # Datové řádky tabulky vždy pokrývají i sloupec Source; jakmile řádek
            # nedosahuje této délky, jde už o souhrnný text za tabulkou
            # (např. "2 upgrades available." nebo "N package(s) have..."), a tabulka končí.
            if ($line.Length -lt $sourceStart) {
                break
            }

            $name = $line.Substring($nameStart, $idStart - $nameStart).Trim()
            $id = $line.Substring($idStart, $versionStart - $idStart).Trim()

            if ([string]::IsNullOrWhiteSpace($id)) {
                break
            }

            $current = $line.Substring($versionStart, $availableStart - $versionStart).Trim()
            $available = $line.Substring($availableStart, $sourceStart - $availableStart).Trim()
            $source = $line.Substring($sourceStart).Trim()

            $updates.Add([PSCustomObject]@{
                Name = $name
                Id = $id
                CurrentVersion = $current
                AvailableVersion = $available
                Source = $source
            })
        }
    }

    $status = if ($updates.Count -gt 0) { 'OK' } else { 'Nenalezeny žádné aktualizace nebo se nepodařilo zpracovat výstup' }

    return [ordered]@{
        Status = $status
        Updates = $updates
        RawOutput = $raw.Trim()
    }
}

Export-ModuleMember -Function Get-AvailableSoftwareUpdates
