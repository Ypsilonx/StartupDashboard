Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Načte přehled zpráv z RSS feedů.

.PARAMETER Feeds
Seznam feedů ve tvaru @{ name = '...'; url = '...' }.

.PARAMETER MaxItemsPerFeed
Maximální počet položek na jeden feed.

.OUTPUTS
System.Object[]
#>
function Get-NewsFeedItems {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Feeds,

        [Parameter()]
        [int]$MaxItemsPerFeed = 5
    )

    function Convert-NewsNodeToText {
        param([Parameter()][object]$Node)

        if ($null -eq $Node) {
            return ''
        }

        if ($Node -is [System.Xml.XmlElement]) {
            return $Node.InnerText.Trim()
        }

        if ($Node.PSObject.Properties['#text']) {
            return ([string]$Node.'#text').Trim()
        }

        return ([string]$Node).Trim()
    }

    function Convert-NewsNodeToAnnotation {
        param([Parameter()][object]$Node)

        $raw = Convert-NewsNodeToText -Node $Node
        if ([string]::IsNullOrWhiteSpace($raw)) {
            return ''
        }

        # Popisky ve feedech často obsahují HTML značky (např. <p>, <img>) - pro krátkou
        # anotaci je odstraníme a dekódujeme HTML entity (&amp; apod.).
        $stripped = ($raw -replace '<[^>]+>', ' ') -replace '\s+', ' '
        $decoded = [System.Net.WebUtility]::HtmlDecode($stripped).Trim()

        if ($decoded.Length -gt 220) {
            $decoded = $decoded.Substring(0, 220).TrimEnd() + '…'
        }

        return $decoded
    }

    function Resolve-NewsItemLink {
        param([Parameter(Mandatory = $true)][object]$Entry)

        $link = Convert-NewsNodeToText -Node $Entry.link
        if (-not [string]::IsNullOrWhiteSpace($link)) {
            return $link
        }

        if ($Entry.link -and $Entry.link.href) {
            $atomLink = Convert-NewsNodeToText -Node $Entry.link.href
            if (-not [string]::IsNullOrWhiteSpace($atomLink)) {
                return $atomLink
            }
        }

        if ($Entry.guid) {
            $guidLink = Convert-NewsNodeToText -Node $Entry.guid
            if ($guidLink -match '^https?://') {
                return $guidLink
            }
        }

        return ''
    }

    $items = New-Object System.Collections.Generic.List[object]

    # Stahuje se souběžně, jinak by jeden pomalý server zdržel všechny ostatní zdroje.
    $responses = @($Feeds | ForEach-Object -ThrottleLimit 8 -Parallel {
        $result = @{ Url = [string]$_.url; Content = ''; Error = '' }
        if (-not [string]::IsNullOrWhiteSpace($result.Url)) {
            try {
                $result.Content = (Invoke-WebRequest -Uri $result.Url -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop).Content
            }
            catch {
                $result.Error = $_.Exception.Message
            }
        }
        $result
    })

    foreach ($feed in $Feeds) {
        $sourceName = [string]$feed.name
        $url = [string]$feed.url

        if ([string]::IsNullOrWhiteSpace($url)) {
            continue
        }

        try {
            $response = $responses | Where-Object { $_.Url -eq $url } | Select-Object -First 1
            if ($response.Error -ne '') {
                throw $response.Error
            }
            [xml]$rss = $response.Content
            $feedItems = @()
            if ($rss.rss -and $rss.rss.channel -and $rss.rss.channel.item) {
                $feedItems = @($rss.rss.channel.item | Select-Object -First $MaxItemsPerFeed)
            }
            elseif ($rss.feed -and $rss.feed.entry) {
                $feedItems = @($rss.feed.entry | Select-Object -First $MaxItemsPerFeed)
            }

            foreach ($entry in $feedItems) {
                $published = $null
                if ($entry.pubDate) {
                    try {
                        $published = (Get-Date (Convert-NewsNodeToText -Node $entry.pubDate))
                    }
                    catch {
                        $published = $null
                    }
                }
                elseif ($entry.updated) {
                    try {
                        $published = (Get-Date (Convert-NewsNodeToText -Node $entry.updated))
                    }
                    catch {
                        $published = $null
                    }
                }
                elseif ($entry.published) {
                    try {
                        $published = (Get-Date (Convert-NewsNodeToText -Node $entry.published))
                    }
                    catch {
                        $published = $null
                    }
                }

                $titleText = Convert-NewsNodeToText -Node $entry.title
                $linkText = Resolve-NewsItemLink -Entry $entry
                if ([string]::IsNullOrWhiteSpace($titleText)) {
                    $titleText = '(bez názvu)'
                }

                $descriptionNode = if ($entry.description) { $entry.description }
                    elseif ($entry.summary) { $entry.summary }
                    elseif ($entry.'content:encoded') { $entry.'content:encoded' }
                    elseif ($entry.content) { $entry.content }
                    else { $null }
                $annotationText = Convert-NewsNodeToAnnotation -Node $descriptionNode

                $items.Add([PSCustomObject]@{
                    Source = $sourceName
                    Title = $titleText
                    Link = $linkText
                    Published = $published
                    Description = $annotationText
                })
            }
        }
        catch {
            $items.Add([PSCustomObject]@{
                Source = $sourceName
                Title = ('Chyba načítání feedu: {0}' -f $_.Exception.Message)
                Link = ''
                Published = $null
                Description = ''
            })
        }
    }

    return $items |
        Sort-Object @{ Expression = { if ($null -eq $_.Published) { [datetime]::MinValue } else { $_.Published } }; Descending = $true }
}

Export-ModuleMember -Function Get-NewsFeedItems
