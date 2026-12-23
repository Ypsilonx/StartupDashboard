# Panel Hry: obaly nainstalovaných her ze Steamu, kliknutí hru spustí.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje BackgroundJob.ps1, ImageTiles.ps1, $statusLabel a $script:Palette.

# Velikost obalu (px), poměr stran obalů ve Steamu je 2:3. Vejdou se čtyři vedle sebe.
$script:GameCoverSize = New-Object System.Drawing.Size(140, 210)
$script:IsLoadingGames = $false

$gamesGroup = New-Object System.Windows.Forms.GroupBox
$gamesGroup.Text = 'Hry'
$gamesGroup.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$gamesGroup.BackColor = [System.Drawing.Color]::Transparent

$gamesHintLabel = New-Object System.Windows.Forms.Label
$gamesHintLabel.Dock = 'Top'
$gamesHintLabel.Height = 30
$gamesHintLabel.Padding = New-Object System.Windows.Forms.Padding(8, 0, 8, 0)
$gamesHintLabel.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$gamesHintLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft

$gamesPanel = New-Object System.Windows.Forms.FlowLayoutPanel
$gamesPanel.Dock = 'Fill'
$gamesPanel.Padding = New-Object System.Windows.Forms.Padding(4)
$gamesPanel.AutoScroll = $true

$gamesToolTip = New-Object System.Windows.Forms.ToolTip

[void]$gamesGroup.Controls.Add($gamesPanel)
[void]$gamesGroup.Controls.Add($gamesHintLabel)

$launchGame = {
    param($sender, $e)
    $game = $sender.Tag
    try {
        Start-Process -FilePath ('steam://rungameid/{0}' -f $game.Id) | Out-Null
        $statusLabel.Text = 'Stav: spouštím {0} přes Steam' -f $game.Name
    }
    catch {
        $statusLabel.Text = 'Stav: hru {0} se nepodařilo spustit - {1}' -f $game.Name, $_.Exception.Message
    }
}

<#
.SYNOPSIS
Načte na pozadí hry a obaly ze Steamu a zobrazí je.

.OUTPUTS
System.Void
#>
function Start-GamesLoad {
    if ($script:IsLoadingGames) {
        return
    }

    $script:IsLoadingGames = $true
    $gamesHintLabel.Text = 'Načítám hry ze Steamu...'
    Start-BackgroundJob -ArgumentList $script:GameCoverSize -ScriptBlock {
        param($moduleDirectory, $coverSize)
        $ErrorActionPreference = 'Stop'
        Import-Module (Join-Path $moduleDirectory 'SteamLibrary.psm1')
        foreach ($game in Get-SteamGames) {
            [PSCustomObject]@{ Game = $game; Cover = Get-SteamCoverImage -Path $game.CoverPath -Size $coverSize }
        }
    } -OnComplete {
        param($output, $errorText)
        $script:IsLoadingGames = $false
        if ($errorText -ne '') {
            $gamesHintLabel.Text = $errorText
            return
        }
        Show-Games -Items $output
    }
}

<#
.SYNOPSIS
Zobrazí dlaždice her a uvolní předchozí.

.PARAMETER Items
Objekty s vlastnostmi Game (viz Get-SteamGames) a Cover (bitmapa, nebo $null).

.OUTPUTS
System.Void
#>
function Show-Games {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Items
    )

    $gamesPanel.SuspendLayout()
    $gamesToolTip.RemoveAll()
    Clear-ImageTiles -Panel $gamesPanel
    foreach ($item in $Items) {
        $tile = New-ImageTile -ImageSize $script:GameCoverSize -Image $item.Cover -Text $item.Game.Name -Tag $item.Game
        $played = if ($null -ne $item.Game.LastPlayed) { 'naposledy {0:d. M. yyyy}' -f $item.Game.LastPlayed } else { 'zatím nehráno' }
        $gamesToolTip.SetToolTip($tile, ('{0} ({1})' -f $item.Game.Name, $played))
        $tile.Add_Click($launchGame)
        [void]$gamesPanel.Controls.Add($tile)
    }
    $gamesPanel.ResumeLayout()

    Update-GamesColors
    $gamesHintLabel.Text = if ($Items.Count -eq 0) {
        'Ve Steamu není nainstalovaná žádná hra.'
    }
    else {
        'Nainstalované hry: {0}. Naposledy hrané jsou nahoře, kliknutím spustíš.' -f $Items.Count
    }
}

<#
.SYNOPSIS
Obarví panel podle motivu.

.OUTPUTS
System.Void
#>
function Update-GamesColors {
    $gamesGroup.ForeColor = $script:Palette.TextPrimary
    $gamesHintLabel.ForeColor = $script:Palette.TextSecondary
    foreach ($tile in $gamesPanel.Controls) {
        $tile.BackColor = if ($null -ne $tile.Image) { $script:Palette.FormBack } else { $script:Palette.GridHeaderBack }
        $tile.ForeColor = $script:Palette.ButtonText
    }
}
