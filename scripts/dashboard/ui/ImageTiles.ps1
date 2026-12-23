# Dlaždice s obrázkem pro panely Hry a Fotky a videa.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1. Vyžaduje $script:Palette.

<#
.SYNOPSIS
Vytvoří klikací dlaždici s obrázkem. Po najetí myší má modrý rámeček.

.PARAMETER ImageSize
Velikost místa pro obrázek.

.PARAMETER Image
Obrázek, nebo $null. Uvolní ho Clear-ImageTiles.

.PARAMETER Text
Název; na dlaždici je vidět jen bez obrázku.

.PARAMETER Tag
Data pro obsluhu kliknutí.

.OUTPUTS
System.Windows.Forms.Button
#>
function New-ImageTile {
    param(
        [Parameter(Mandatory = $true)]
        [System.Drawing.Size]$ImageSize,

        [Parameter()]
        [System.Drawing.Image]$Image,

        [Parameter(Mandatory = $true)]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [object]$Tag
    )

    $tile = New-Object System.Windows.Forms.Button
    $tile.Size = New-Object System.Drawing.Size(($ImageSize.Width + 6), ($ImageSize.Height + 6))
    $tile.Margin = New-Object System.Windows.Forms.Padding(2)
    $tile.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $tile.FlatAppearance.BorderSize = 0
    $tile.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(54, 118, 189)
    $tile.Cursor = [System.Windows.Forms.Cursors]::Hand
    $tile.UseMnemonic = $false
    $tile.AutoEllipsis = $true
    $tile.AccessibleName = $Text
    $tile.Tag = $Tag
    if ($null -ne $Image) {
        $tile.Image = $Image
    }
    else {
        $tile.Text = $Text
    }
    return $tile
}

<#
.SYNOPSIS
Odebere z panelu všechny dlaždice a uvolní jejich obrázky.

.PARAMETER Panel
Panel s dlaždicemi.

.OUTPUTS
System.Void
#>
function Clear-ImageTiles {
    param(
        [Parameter(Mandatory = $true)]
        [System.Windows.Forms.Control]$Panel
    )

    $oldTiles = @($Panel.Controls)
    $Panel.Controls.Clear()
    foreach ($tile in $oldTiles) {
        if ($null -ne $tile.Image) {
            $tile.Image.Dispose()
        }
        $tile.Dispose()
    }
}
