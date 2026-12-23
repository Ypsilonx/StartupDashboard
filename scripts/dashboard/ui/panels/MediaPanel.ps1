# Panel Fotky a videa: náhledy nejnovějších souborů z vybraných složek, kliknutí soubor otevře.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje BackgroundJob.ps1, ImageTiles.ps1, $config, $script:ActiveConfigPath a $statusLabel.
# Soubory se jen čtou, dashboard je nikdy nemaže ani nepřesouvá.

# Velikost náhledu (px) a nejvyšší počet zobrazených souborů. Čtyři náhledy se vejdou vedle sebe.
$script:MediaThumbnailSize = New-Object System.Drawing.Size(140, 105)
$script:MediaLimit = 60

$script:IsLoadingMedia = $false
$script:IsMediaReloadPending = $false
$script:MediaFolders = @($config['mediaFolders'] | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })

$mediaGroup = New-Object System.Windows.Forms.GroupBox
$mediaGroup.Text = 'Fotky a videa'
$mediaGroup.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$mediaGroup.BackColor = [System.Drawing.Color]::Transparent

$mediaHeaderRow = New-Object System.Windows.Forms.Panel
$mediaHeaderRow.Dock = 'Top'
$mediaHeaderRow.Height = 40
$mediaHeaderRow.Padding = New-Object System.Windows.Forms.Padding(8, 5, 8, 5)
$mediaHeaderRow.BackColor = [System.Drawing.Color]::Transparent

$mediaHintLabel = New-Object System.Windows.Forms.Label
$mediaHintLabel.Dock = 'Fill'
$mediaHintLabel.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$mediaHintLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$mediaHintLabel.AutoEllipsis = $true

$addMediaFolderButton = New-Object System.Windows.Forms.Button
$addMediaFolderButton.Text = '+ Přidat složku'
$addMediaFolderButton.Dock = 'Right'
$addMediaFolderButton.Width = 125

$removeMediaFolderButton = New-Object System.Windows.Forms.Button
$removeMediaFolderButton.Text = 'Odebrat…'
$removeMediaFolderButton.Dock = 'Right'
$removeMediaFolderButton.Width = 90

# Popisek vyplní zbytek řádku, proto se přidává první; tlačítka se skládají zprava.
[void]$mediaHeaderRow.Controls.Add($mediaHintLabel)
[void]$mediaHeaderRow.Controls.Add($removeMediaFolderButton)
[void]$mediaHeaderRow.Controls.Add($addMediaFolderButton)

$mediaPanel = New-Object System.Windows.Forms.FlowLayoutPanel
$mediaPanel.Dock = 'Fill'
$mediaPanel.Padding = New-Object System.Windows.Forms.Padding(4)
$mediaPanel.AutoScroll = $true

$mediaToolTip = New-Object System.Windows.Forms.ToolTip
$mediaFolderMenu = New-Object System.Windows.Forms.ContextMenuStrip

[void]$mediaGroup.Controls.Add($mediaPanel)
[void]$mediaGroup.Controls.Add($mediaHeaderRow)

$openMediaFile = {
    param($sender, $e)
    try {
        # -LiteralPath kvůli hranatým závorkám v názvech souborů.
        Invoke-Item -LiteralPath $sender.Tag.Path
    }
    catch {
        $statusLabel.Text = 'Stav: soubor {0} se nepodařilo otevřít - {1}' -f $sender.Tag.Name, $_.Exception.Message
    }
}

# Značka přehrávání v rohu odliší video od fotky.
$paintVideoMark = {
    param($sender, $e)
    $markFont = New-Object System.Drawing.Font('Segoe MDL2 Assets', 11)
    $backBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(170, 0, 0, 0))
    $e.Graphics.FillRectangle($backBrush, 6, ($sender.Height - 30), 26, 24)
    $e.Graphics.DrawString([string][char]0xE768, $markFont, [System.Drawing.Brushes]::White, 9, ($sender.Height - 26))
    $backBrush.Dispose()
    $markFont.Dispose()
}

<#
.SYNOPSIS
Uloží nový seznam složek do konfigurace a načte je.

.PARAMETER Folders
Cesty ke složkám.

.OUTPUTS
System.Void
#>
function Set-MediaFolders {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Folders
    )

    $script:MediaFolders = $Folders
    $config['mediaFolders'] = $Folders
    try {
        Save-DashboardConfig -Config $config -ConfigPath $script:ActiveConfigPath
    }
    catch {
        $statusLabel.Text = 'Stav: složky se nepodařilo uložit - {0}' -f $_.Exception.Message
    }
    Start-MediaLoad
}

<#
.SYNOPSIS
Načte na pozadí nejnovější fotky a videa a zobrazí je.

.OUTPUTS
System.Void
#>
function Start-MediaLoad {
    $removeMediaFolderButton.Enabled = $script:MediaFolders.Count -gt 0
    if ($script:IsLoadingMedia) {
        # Složky se změnily během načítání, výsledek už by neplatil.
        $script:IsMediaReloadPending = $true
        return
    }

    if ($script:MediaFolders.Count -eq 0) {
        Clear-ImageTiles -Panel $mediaPanel
        $mediaHintLabel.Text = 'Zatím není vybraná žádná složka.'
        return
    }

    $script:IsLoadingMedia = $true
    $mediaHintLabel.Text = 'Načítám náhledy...'
    Start-BackgroundJob -ArgumentList $script:MediaFolders, $script:MediaLimit, $script:MediaThumbnailSize -ScriptBlock {
        param($moduleDirectory, $folders, $limit, $thumbnailSize)
        $ErrorActionPreference = 'Stop'
        Import-Module (Join-Path $moduleDirectory 'MediaLibrary.psm1')
        $media = Get-MediaFiles -Folders $folders -Limit $limit
        [PSCustomObject]@{
            Missing = $media.Missing
            Items = @(foreach ($file in $media.Files) {
                [PSCustomObject]@{
                    File = $file
                    Thumbnail = Get-MediaThumbnail -Path $file.Path -Size $thumbnailSize -CacheOnly:$file.IsCloudOnly
                }
            })
        }
    } -OnComplete {
        param($output, $errorText)
        $script:IsLoadingMedia = $false
        if ($script:IsMediaReloadPending) {
            $script:IsMediaReloadPending = $false
            foreach ($item in @($output | ForEach-Object { $_.Items })) {
                if ($null -ne $item.Thumbnail) {
                    $item.Thumbnail.Dispose()
                }
            }
            Start-MediaLoad
        }
        elseif ($errorText -ne '') {
            $mediaHintLabel.Text = 'Náhledy se nepodařilo načíst: {0}' -f $errorText
        }
        else {
            Show-Media -Items $output[0].Items -Missing $output[0].Missing
        }
    }
}

<#
.SYNOPSIS
Zobrazí náhledy a uvolní předchozí.

.PARAMETER Items
Objekty s vlastnostmi File (viz Get-MediaFiles) a Thumbnail (bitmapa, nebo $null).

.PARAMETER Missing
Složky, které teď nejsou dostupné.

.OUTPUTS
System.Void
#>
function Show-Media {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Items,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Missing
    )

    $mediaPanel.SuspendLayout()
    Clear-ImageTiles -Panel $mediaPanel
    foreach ($item in $Items) {
        $tile = New-ImageTile -ImageSize $script:MediaThumbnailSize -Image $item.Thumbnail -Text $item.File.Name -Tag $item.File
        $mediaToolTip.SetToolTip($tile, ('{0} ({1:d. M. yyyy})' -f $item.File.Name, $item.File.Modified))
        $tile.Add_Click($openMediaFile)
        if ($item.File.IsVideo) {
            $tile.Add_Paint($paintVideoMark)
        }
        [void]$mediaPanel.Controls.Add($tile)
    }
    $mediaPanel.ResumeLayout()
    Update-MediaColors

    $hint = if ($Items.Count -eq 0) { 'Ve vybraných složkách nejsou fotky ani videa.' }
        elseif ($Items.Count -ge $script:MediaLimit) { '{0} nejnovějších, kliknutím otevřeš.' -f $Items.Count }
        else { 'Souborů: {0}, kliknutím otevřeš.' -f $Items.Count }
    if ($Missing.Count -gt 0) {
        $hint = 'Nedostupné: {0}. {1}' -f ($Missing -join ', '), $hint
    }
    $mediaHintLabel.Text = $hint
}

<#
.SYNOPSIS
Obarví panel podle motivu.

.OUTPUTS
System.Void
#>
function Update-MediaColors {
    $mediaGroup.ForeColor = $script:Palette.TextPrimary
    $mediaHintLabel.ForeColor = $script:Palette.TextSecondary
    foreach ($button in $addMediaFolderButton, $removeMediaFolderButton) {
        $button.BackColor = $script:Palette.ButtonBack
        $button.ForeColor = $script:Palette.ButtonText
    }
    foreach ($tile in $mediaPanel.Controls) {
        $tile.BackColor = $script:Palette.GridHeaderBack
        $tile.ForeColor = $script:Palette.ButtonText
    }
}

$addMediaFolderButton.Add_Click({
    $folderDialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $folderDialog.Description = 'Vyber složku s fotkami nebo videi (berou se i podsložky)'
    $folderDialog.UseDescriptionForTitle = $true
    $folderDialog.ShowNewFolderButton = $false
    if ($folderDialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK -and $folderDialog.SelectedPath -notin $script:MediaFolders) {
        Set-MediaFolders -Folders (@($script:MediaFolders) + $folderDialog.SelectedPath)
    }
    $folderDialog.Dispose()
})

$removeMediaFolderButton.Add_Click({
    $mediaFolderMenu.Items.Clear()
    foreach ($folder in $script:MediaFolders) {
        # Zdvojené & se v nabídce zobrazí jako jedno.
        $menuItem = $mediaFolderMenu.Items.Add($folder.Replace('&', '&&'))
        $menuItem.Tag = $folder
        $menuItem.Add_Click({
            param($sender, $e)
            Set-MediaFolders -Folders @($script:MediaFolders | Where-Object { $_ -ne $sender.Tag })
        })
    }
    $mediaFolderMenu.Show($removeMediaFolderButton, 0, $removeMediaFolderButton.Height)
})
