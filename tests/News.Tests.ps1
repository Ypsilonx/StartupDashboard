<#
.SYNOPSIS
Testy čtení zpráv z RSS a Atom (bez sítě, nedostupný zdroj je zavřený port na tomto počítači).

.DESCRIPTION
Chrání: zapnutí zdroje bez vlastnosti enabled, krátkou chybu u stránky, která není feed, Atom včetně výběru správného odkazu, RSS položky bez data a popisku, prázdný kanál
a to, že nedostupný zdroj skončí v Errors, ne mezi zprávami.
Spuštění: pwsh -NoProfile -File tests/News.Tests.ps1
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path -Path $PSScriptRoot -ChildPath '..\scripts\dashboard\modules\News.psm1') -Force

$rss = '<rss version="2.0" xmlns:media="http://search.yahoo.com/mrss/"><channel><title>K</title>
<item><title><![CDATA[Úplná & celá]]></title><link>https://a.cz/1</link><pubDate>Wed, 23 Dec 2026 10:00:00 +0100</pubDate><media:description>špatně</media:description><description>&lt;p&gt;Popis&lt;/p&gt;</description></item>
<item><title>Bez data</title><guid>https://a.cz/2</guid></item></channel></rss>'
$atom = '<feed xmlns="http://www.w3.org/2005/Atom"><title>K</title><entry><title>Atom</title>
<link rel="replies" href="https://a.cz/komentare"/><link rel="alternate" href="https://a.cz/3"/><updated>2026-12-23T10:00:00Z</updated><summary>Souhrn</summary></entry></feed>'

$format = { '{0}|{1}|{2}|{3}' -f $_.Title, $_.Link, ($null -ne $_.Published), $_.Description }
$unreachable = Get-NewsFeedItems -Feeds @([PSCustomObject]@{ name = 'Mimo'; url = 'http://127.0.0.1:1/rss' })
$notFeed = try { ConvertFrom-NewsXml -Xml '<!DOCTYPE html><html><br></html>' -SourceName 'A' -MaxItems 5 } catch { $_.Exception.Message }
$enabled = @('{"name":"A"}', '{"enabled":true}', '{"enabled":false}') | ForEach-Object { Test-NewsFeedEnabled -Feed ($_ | ConvertFrom-Json) }
$cases = @(
    , @('stránka místo feedu', 'Adresa nevrací RSS ani Atom.', $notFeed)
    , @('zapnuté zdroje', 'True True False', ($enabled -join ' '))
    , @('RSS', 'Úplná & celá|https://a.cz/1|True|Popis; Bez data|https://a.cz/2|False|', ((ConvertFrom-NewsXml -Xml $rss -SourceName 'A' -MaxItems 5 | ForEach-Object $format) -join '; '))
    , @('Atom', 'Atom|https://a.cz/3|True|Souhrn', ((ConvertFrom-NewsXml -Xml $atom -SourceName 'A' -MaxItems 5 | ForEach-Object $format) -join '; '))
    , @('prázdný kanál', 0, @(ConvertFrom-NewsXml -Xml '<rss><channel/></rss>' -SourceName 'A' -MaxItems 5).Count)
    , @('nedostupný zdroj', '0|Mimo', ('{0}|{1}' -f $unreachable.Items.Count, ($unreachable.Errors.Source -join ',')))
)
$failed = 0
foreach ($case in $cases) {
    if ($case[1] -cne $case[2]) {
        $failed++
        Write-Host "CHYBA $($case[0]) - očekáváno '$($case[1])', je '$($case[2])'"
    }
}
if ($failed -gt 0) {
    exit 1
}
Write-Host 'Vše prošlo.'
