Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Přečte text prvního neprázdného podřízeného prvku.

.PARAMETER Node
Položka feedu.

.PARAMETER Names
Názvy prvků podle priority. Nejdřív se hledá přesný název, pak název bez ohledu na předponu
(aby např. media:description nepředběhl description).

.OUTPUTS
System.String - prázdný řetězec, pokud žádný prvek není.
#>
function Get-NewsNodeText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [System.Xml.XmlNode]$Node,

        [Parameter(Mandatory = $true)]
        [string[]]$Names
    )

    foreach ($name in $Names) {
        foreach ($test in "name()='$name'", "local-name()='$name'") {
            $child = $Node.SelectSingleNode("*[$test and normalize-space(.)!='']")
            if ($null -ne $child) {
                return $child.InnerText.Trim()
            }
        }
    }
    return ''
}

<#
.SYNOPSIS
Zkrátí popisek článku na čistý text bez HTML.

.PARAMETER Text
Popisek z feedu.

.OUTPUTS
System.String
#>
function ConvertTo-NewsAnnotation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text
    )

    # Popisky ve feedech často obsahují HTML značky (např. <p>, <img>) a entity (&amp;).
    $stripped = ($Text -replace '<[^>]+>', ' ') -replace '\s+', ' '
    $decoded = [System.Net.WebUtility]::HtmlDecode($stripped).Trim()
    if ($decoded.Length -gt 220) {
        $decoded = $decoded.Substring(0, 220).TrimEnd() + '…'
    }
    return $decoded
}

<#
.SYNOPSIS
Najde odkaz na článek.

.PARAMETER Node
Položka feedu.

.OUTPUTS
System.String - prázdný řetězec, pokud odkaz není.
#>
function Get-NewsLink {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [System.Xml.XmlNode]$Node
    )

    # Atom má odkaz v atributu a vedle článku může odkazovat i na komentáře nebo přílohy.
    $atomLink = $Node.SelectSingleNode("*[local-name()='link' and @href and (not(@rel) or @rel='alternate')]")
    $candidates = @(
        Get-NewsNodeText -Node $Node -Names 'link'
        if ($null -ne $atomLink) { $atomLink.GetAttribute('href') }
        Get-NewsNodeText -Node $Node -Names 'guid'
    )
    return [string]($candidates | Where-Object { $_ -match '^https?://' } | Select-Object -First 1)
}

<#
.SYNOPSIS
Převede obsah RSS nebo Atom feedu na zprávy.

.PARAMETER Xml
Text feedu.

.PARAMETER SourceName
Název zdroje.

.PARAMETER MaxItems
Nejvyšší počet položek.

.OUTPUTS
Objekty Source, Title, Link, Published (DateTime, nebo $null) a Description.
#>
function ConvertFrom-NewsXml {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Xml,

        [Parameter(Mandatory = $true)]
        [string]$SourceName,

        [Parameter(Mandatory = $true)]
        [int]$MaxItems
    )

    try {
        $document = [xml]$Xml
    }
    catch {
        # Původní chyba obsahuje celý text stažené stránky.
        throw 'Adresa nevrací RSS ani Atom.'
    }
    if ($document.DocumentElement.LocalName -notin 'rss', 'feed', 'RDF') {
        throw 'Adresa nevrací RSS ani Atom.'
    }

    foreach ($entry in $document.SelectNodes("//*[local-name()='item' or local-name()='entry']") | Select-Object -First $MaxItems) {
        $published = $null
        try {
            $published = Get-Date (Get-NewsNodeText -Node $entry -Names 'pubDate', 'published', 'updated', 'date')
        }
        catch {
            # Chybějící nebo nečitelné datum zprávu nevyřadí, jen bude na konci seznamu.
        }

        $title = Get-NewsNodeText -Node $entry -Names 'title'
        [PSCustomObject]@{
            Source = $SourceName
            Title = if ($title -ne '') { $title } else { '(bez názvu)' }
            Link = Get-NewsLink -Node $entry
            Published = $published
            Description = ConvertTo-NewsAnnotation -Text (Get-NewsNodeText -Node $entry -Names 'description', 'summary', 'encoded', 'content')
        }
    }
}

<#
.SYNOPSIS
Načte přehled zpráv z RSS a Atom feedů.

.PARAMETER Feeds
Seznam feedů ve tvaru @{ name = '...'; url = '...' }.

.PARAMETER MaxItemsPerFeed
Maximální počet položek na jeden feed.

.OUTPUTS
PSCustomObject: Items (zprávy, viz ConvertFrom-NewsXml) a Errors (objekty Source a Message pro
zdroje, které se nepodařilo načíst).
#>
function Get-NewsFeedItems {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Feeds,

        [Parameter()]
        [int]$MaxItemsPerFeed = 5
    )

    # Stahuje se souběžně, jinak by jeden pomalý server zdržel všechny ostatní zdroje.
    $responses = @($Feeds | Where-Object { -not [string]::IsNullOrWhiteSpace($_.url) } | ForEach-Object -ThrottleLimit 8 -Parallel {
        $result = @{ Source = [string]$_.name; Content = ''; Error = '' }
        try {
            $result.Content = [string](Invoke-WebRequest -Uri ([string]$_.url) -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop).Content
        }
        catch {
            $result.Error = $_.Exception.Message
        }
        $result
    })

    $items = @()
    $errors = @()
    foreach ($response in $responses) {
        try {
            if ($response.Error -ne '') {
                throw $response.Error
            }
            $items += @(ConvertFrom-NewsXml -Xml $response.Content -SourceName $response.Source -MaxItems $MaxItemsPerFeed)
        }
        catch {
            $errors += [PSCustomObject]@{ Source = $response.Source; Message = $_.Exception.Message }
        }
    }

    return [PSCustomObject]@{ Items = $items; Errors = $errors }
}

<#
.SYNOPSIS
Zjistí, jestli se má zdroj stahovat.

.PARAMETER Feed
Zdroj z konfigurace. Bez vlastnosti enabled je zapnutý.

.OUTPUTS
System.Boolean
#>
function Test-NewsFeedEnabled {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Feed
    )

    return $null -eq $Feed.PSObject.Properties['enabled'] -or $Feed.enabled -ne $false
}

Export-ModuleMember -Function Get-NewsFeedItems, ConvertFrom-NewsXml, Test-NewsFeedEnabled
