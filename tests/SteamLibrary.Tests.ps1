<#
.SYNOPSIS
Test čtení knihovny Steamu nad vymyšlenou knihovnou v dočasné složce.

.DESCRIPTION
Chrání: řazení podle posledního hraní, vynechání nedostahovaných položek a nástrojů, uvozovky
v názvu, obě umístění obalu a knihovnu na odpojeném disku.
Spuštění: pwsh -NoProfile -File tests/SteamLibrary.Tests.ps1
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path -Path $PSScriptRoot -ChildPath '..\scripts\dashboard\modules\SteamLibrary.psm1') -Force

$root = Join-Path ([System.IO.Path]::GetTempPath()) ('steam-test-' + [guid]::NewGuid())
$apps = Join-Path $root 'steamapps'
$cache = Join-Path $root 'appcache\librarycache'
# Písmeno disku, které na tomto počítači neexistuje.
$missingDrive = 'ZYXWVUTSRQ'.ToCharArray() | Where-Object { -not (Test-Path "${_}:\") } | Select-Object -First 1

try {
    [void](New-Item -ItemType Directory -Path $apps, "$cache\10", "$cache\20\abc123")
    $escapedRoot = $root.Replace('\', '\\')
    Set-Content "$apps\libraryfolders.vdf" -Encoding UTF8 -Value "`"libraryfolders`" { `"0`" { `"path`" `"${missingDrive}:\\Hry`" } `"1`" { `"path`" `"$escapedRoot`" } }"
    $manifests = @(
        @('10', 'Stará hra', 4, 1700000000), @('20', 'Čtyřlístek \"Speciál\"', 4, 1750000000),
        @('30', 'Nehraná', 4, 0), @('40', 'Stahuje se', 1026, 1760000000), @('228980', 'Steamworks', 4, 1760000000)
    )
    foreach ($entry in $manifests) {
        Set-Content "$apps\appmanifest_$($entry[0]).acf" -Encoding UTF8 -Value ("`"AppState`"`n{{`n`t`"appid`"`t`t`"{0}`"`n`t`"name`"`t`t`"{1}`"`n`t`"StateFlags`"`t`t`"{2}`"`n`t`"LastPlayed`"`t`t`"{3}`"`n}}" -f $entry)
    }
    Set-Content "$cache\10\library_600x900.jpg", "$cache\20\abc123\library_capsule.jpg", "$cache\20\library_hero.jpg" -Value 'x'

    $games = Get-SteamGames -SteamPath $root
    $actual = ($games | ForEach-Object { '{0}={1}' -f $_.Name, ($_.CoverPath ? (Split-Path $_.CoverPath -Leaf) : '-') }) -join '; '
    $expected = 'Čtyřlístek "Speciál"=library_capsule.jpg; Stará hra=library_600x900.jpg; Nehraná=-'
    if ($actual -cne $expected) {
        Write-Host "CHYBA - očekáváno '$expected', je '$actual'"
        exit 1
    }
    Write-Host 'Vše prošlo.'
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}
