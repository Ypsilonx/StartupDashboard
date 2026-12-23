# Panel Aplikace: dlaždice pro rychlé spuštění, dialog pro přidání a ukládání.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje ImageTiles.ps1, $config a $script:ActiveConfigPath.

<#
.SYNOPSIS
Otevře dialog pro přidání aplikace do panelu rychlého spuštění.

.OUTPUTS
System.Management.Automation.PSCustomObject se jmény vlastností name/path, nebo $null při zrušení.
#>
function Show-AddQuickAppDialog {
    $palette = Get-DashboardThemePalette -Mode $script:CurrentThemeMode

    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Přidat aplikaci'
    $dialog.StartPosition = 'CenterParent'
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.Size = New-Object System.Drawing.Size(460, 190)
    $dialog.BackColor = $palette.FormBack

    $nameLabel = New-Object System.Windows.Forms.Label
    $nameLabel.Text = 'Název:'
    $nameLabel.Location = New-Object System.Drawing.Point(12, 18)
    $nameLabel.Size = New-Object System.Drawing.Size(80, 22)
    $nameLabel.ForeColor = $palette.TextSecondary

    $nameBox = New-Object System.Windows.Forms.TextBox
    $nameBox.Location = New-Object System.Drawing.Point(100, 15)
    $nameBox.Size = New-Object System.Drawing.Size(330, 22)
    $nameBox.BackColor = $palette.GridBack
    $nameBox.ForeColor = $palette.GridText

    $pathLabel = New-Object System.Windows.Forms.Label
    $pathLabel.Text = 'Cesta:'
    $pathLabel.Location = New-Object System.Drawing.Point(12, 52)
    $pathLabel.Size = New-Object System.Drawing.Size(80, 22)
    $pathLabel.ForeColor = $palette.TextSecondary

    $pathBox = New-Object System.Windows.Forms.TextBox
    $pathBox.Location = New-Object System.Drawing.Point(100, 49)
    $pathBox.Size = New-Object System.Drawing.Size(250, 22)
    $pathBox.BackColor = $palette.GridBack
    $pathBox.ForeColor = $palette.GridText

    $browseButton = New-Object System.Windows.Forms.Button
    $browseButton.Text = 'Procházet...'
    $browseButton.Location = New-Object System.Drawing.Point(358, 47)
    $browseButton.Size = New-Object System.Drawing.Size(72, 26)
    $browseButton.BackColor = $palette.ButtonBack
    $browseButton.ForeColor = $palette.ButtonText

    $browseButton.Add_Click({
        $openDialog = New-Object System.Windows.Forms.OpenFileDialog
        $openDialog.Filter = 'Aplikace a zástupci (*.exe;*.lnk)|*.exe;*.lnk|Všechny soubory (*.*)|*.*'
        if ($openDialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $pathBox.Text = $openDialog.FileName
            if ([string]::IsNullOrWhiteSpace($nameBox.Text)) {
                $nameBox.Text = [System.IO.Path]::GetFileNameWithoutExtension($openDialog.FileName)
            }
        }
    })

    $okButton = New-Object System.Windows.Forms.Button
    $okButton.Text = 'Přidat'
    $okButton.Location = New-Object System.Drawing.Point(254, 116)
    $okButton.Size = New-Object System.Drawing.Size(80, 30)
    $okButton.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $okButton.BackColor = $palette.ButtonBack
    $okButton.ForeColor = $palette.ButtonText

    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = 'Zrušit'
    $cancelButton.Location = New-Object System.Drawing.Point(350, 116)
    $cancelButton.Size = New-Object System.Drawing.Size(80, 30)
    $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancelButton.BackColor = $palette.ButtonBack
    $cancelButton.ForeColor = $palette.ButtonText

    [void]$dialog.Controls.AddRange(@($nameLabel, $nameBox, $pathLabel, $pathBox, $browseButton, $okButton, $cancelButton))
    $dialog.AcceptButton = $okButton
    $dialog.CancelButton = $cancelButton

    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        return $null
    }

    if ([string]::IsNullOrWhiteSpace($nameBox.Text) -or [string]::IsNullOrWhiteSpace($pathBox.Text)) {
        [System.Windows.Forms.MessageBox]::Show(
            'Vyplň název i cestu k aplikaci.',
            'Přidat aplikaci',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        ) | Out-Null
        return $null
    }

    return [PSCustomObject]@{
        name = $nameBox.Text.Trim()
        path = $pathBox.Text.Trim()
    }
}

$script:QuickApps = New-Object System.Collections.Generic.List[object]
foreach ($quickApp in @($config.quickApps)) {
    if ($null -eq $quickApp) {
        continue
    }
    $script:QuickApps.Add([PSCustomObject]@{ name = [string]$quickApp.name; path = [string]$quickApp.path })
}

# Velikost dlaždice aplikace (px).
$script:AppTileSize = New-Object System.Drawing.Size(116, 88)

$appsGroup = New-Object System.Windows.Forms.GroupBox
$appsGroup.Text = 'Aplikace'
$appsGroup.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$appsGroup.BackColor = [System.Drawing.Color]::Transparent

$appsHeaderRow = New-Object System.Windows.Forms.Panel
$appsHeaderRow.Dock = 'Top'
$appsHeaderRow.Height = 40
$appsHeaderRow.Padding = New-Object System.Windows.Forms.Padding(8, 5, 8, 5)
$appsHeaderRow.BackColor = [System.Drawing.Color]::Transparent

$appsHintLabel = New-Object System.Windows.Forms.Label
$appsHintLabel.Dock = 'Fill'
$appsHintLabel.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$appsHintLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft

$addQuickAppButton = New-Object System.Windows.Forms.Button
$addQuickAppButton.Text = '+ Přidat'
$addQuickAppButton.Dock = 'Right'
$addQuickAppButton.Width = 100
$addQuickAppButton.BackColor = $script:Palette.ButtonBack
$addQuickAppButton.ForeColor = $script:Palette.ButtonText

[void]$appsHeaderRow.Controls.Add($appsHintLabel)
[void]$appsHeaderRow.Controls.Add($addQuickAppButton)

$quickAppsPanel = New-Object System.Windows.Forms.FlowLayoutPanel
$quickAppsPanel.Dock = 'Fill'
$quickAppsPanel.Padding = New-Object System.Windows.Forms.Padding(4)
$quickAppsPanel.BackColor = [System.Drawing.Color]::Transparent
$quickAppsPanel.AutoScroll = $true

$quickAppsToolTip = New-Object System.Windows.Forms.ToolTip

# Jedna nabídka pro všechny dlaždice, cíl se bere z dlaždice, na které se otevřela.
$quickAppsMenu = New-Object System.Windows.Forms.ContextMenuStrip
$quickAppsMenu.Add_Opening({ $quickAppsMenu.Tag = $quickAppsMenu.SourceControl.Tag })
$quickAppsRemoveItem = $quickAppsMenu.Items.Add('Odebrat')

[void]$appsGroup.Controls.Add($quickAppsPanel)
[void]$appsGroup.Controls.Add($appsHeaderRow)

$saveQuickApps = {
    try {
        $config['quickApps'] = @($script:QuickApps | ForEach-Object {
            [PSCustomObject]@{ name = [string]$_.name; path = [string]$_.path }
        })
        Save-DashboardConfig -Config $config -ConfigPath $script:ActiveConfigPath
    }
    catch {
        [System.Windows.Forms.MessageBox]::Show(
            ("Nepodařilo se uložit konfiguraci rychlého spuštění.`n`n{0}" -f $_.Exception.Message),
            'Rychlé spuštění',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    }
}

$quickAppLaunch = {
    param($sender, $e)
    $appInfo = $sender.Tag
    try {
        Start-Process -FilePath ([string]$appInfo.path) | Out-Null
    }
    catch {
        [System.Windows.Forms.MessageBox]::Show(
            ("Nepodařilo se spustit aplikaci {0}.`n`n{1}" -f $appInfo.name, $_.Exception.Message),
            'Rychlé spuštění',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    }
}

$renderQuickApps = {
    $quickAppsToolTip.RemoveAll()
    Clear-ImageTiles -Panel $quickAppsPanel
    $appsHintLabel.Text = if ($script:QuickApps.Count -eq 0) {
        'Zatím tu nic není. Aplikaci přidáš tlačítkem vpravo.'
    }
    else {
        'Kliknutím spustíš, pravým tlačítkem odebereš.'
    }

    foreach ($quickApp in $script:QuickApps) {
        $appButton = New-Object System.Windows.Forms.Button
        $appButton.Size = $script:AppTileSize
        $appButton.Margin = New-Object System.Windows.Forms.Padding(4)
        $appButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $appButton.FlatAppearance.BorderSize = 0
        $appButton.Font = New-Object System.Drawing.Font('Segoe UI', 9)
        $appButton.Text = [string]$quickApp.name
        $appButton.UseMnemonic = $false
        $appButton.AutoEllipsis = $true
        $appButton.TextImageRelation = [System.Windows.Forms.TextImageRelation]::ImageAboveText
        $appButton.Tag = $quickApp
        $appButton.Cursor = [System.Windows.Forms.Cursors]::Hand
        $appButton.BackColor = $script:Palette.GridHeaderBack
        $appButton.ForeColor = $script:Palette.ButtonText

        try {
            $extractedIcon = [System.Drawing.Icon]::ExtractAssociatedIcon([string]$quickApp.path)
            if ($extractedIcon) {
                $appButton.Image = $extractedIcon.ToBitmap()
                $extractedIcon.Dispose()
            }
        }
        catch {
            # Bez ikony (např. neexistující cesta) zůstane na dlaždici jen název.
        }

        $quickAppsToolTip.SetToolTip($appButton, [string]$quickApp.path)

        $appButton.ContextMenuStrip = $quickAppsMenu
        $appButton.Add_Click($quickAppLaunch)

        [void]$quickAppsPanel.Controls.Add($appButton)
    }
}

$quickAppsRemoveItem.Add_Click({
    [void]$script:QuickApps.Remove($quickAppsMenu.Tag)
    & $saveQuickApps
    & $renderQuickApps
})

$addQuickAppButton.Add_Click({
    $newApp = Show-AddQuickAppDialog
    if ($null -ne $newApp) {
        $script:QuickApps.Add($newApp)
        & $saveQuickApps
        & $renderQuickApps
    }
})

& $renderQuickApps
