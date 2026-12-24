# Okno Nastavení: spouštění po startu Windows, motiv, monitor, zámek polohy okna a zdroje zpráv.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje WindowPosition.ps1, Header.ps1, NewsSourcesEditor.ps1, DashboardRefresh.ps1, $form, $config, $script:ActiveConfigPath a $script:Settings.

<#
.SYNOPSIS
Otevře Nastavení. Motiv a monitor se ukazují hned na dashboardu, Zrušit je vrátí.

.OUTPUTS
System.Void
#>
function Show-SettingsWindow {
    $originalMode = $script:CurrentThemeMode
    $originalLocation = $form.Location
    $autostartEnabled = Test-DashboardAutostart
    $getEnabledFeeds = { @($config.newsFeeds | Where-Object { Test-NewsFeedEnabled -Feed $_ } | ForEach-Object { '{0}|{1}' -f $_.name, $_.url }) -join "`n" }
    $originalFeeds = & $getEnabledFeeds

    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Nastavení'
    $dialog.StartPosition = 'CenterParent'
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.ShowInTaskbar = $false
    $dialog.ClientSize = New-Object System.Drawing.Size(420, 480)
    $dialog.Font = New-Object System.Drawing.Font('Segoe UI', 10)

    $autostartCheckBox = New-Object System.Windows.Forms.CheckBox
    $autostartCheckBox.Text = 'Spouštět po startu Windows'
    $autostartCheckBox.Location = New-Object System.Drawing.Point(20, 18)
    $autostartCheckBox.Size = New-Object System.Drawing.Size(380, 26)
    $autostartCheckBox.Checked = $autostartEnabled

    $themeLabel = New-Object System.Windows.Forms.Label
    $themeLabel.Text = 'Motiv'
    $themeLabel.Location = New-Object System.Drawing.Point(20, 62)
    $themeLabel.Size = New-Object System.Drawing.Size(100, 24)

    $themeButtons = @(
        foreach ($option in @(@('System', 'Podle Windows'), @('Light', 'Světlý'), @('Dark', 'Tmavý'))) {
            $radio = New-Object System.Windows.Forms.RadioButton
            $radio.Tag = $option[0]
            $radio.Text = $option[1]
            $radio.Size = New-Object System.Drawing.Size(200, 26)
            $radio.Checked = $option[0] -eq $script:Settings.Theme
            $radio
        }
    )
    for ($i = 0; $i -lt $themeButtons.Count; $i++) {
        $themeButtons[$i].Location = New-Object System.Drawing.Point(130, (60 + 28 * $i))
    }

    $monitorLabel = New-Object System.Windows.Forms.Label
    $monitorLabel.Text = 'Monitor'
    $monitorLabel.Location = New-Object System.Drawing.Point(20, 162)
    $monitorLabel.Size = New-Object System.Drawing.Size(100, 24)

    $monitorOptions = @(Get-MonitorOptions -Selected $script:Settings.Monitor)
    $monitorComboBox = New-Object System.Windows.Forms.ComboBox
    $monitorComboBox.DropDownStyle = 'DropDownList'
    $monitorComboBox.FlatStyle = 'Flat'
    $monitorComboBox.Location = New-Object System.Drawing.Point(130, 158)
    $monitorComboBox.Size = New-Object System.Drawing.Size(270, 28)
    $monitorComboBox.Items.AddRange([object[]]$monitorOptions.Text)
    $monitorComboBox.SelectedIndex = [Math]::Max(0, [array]::IndexOf([string[]]$monitorOptions.Id, $script:Settings.Monitor))

    $lockCheckBox = New-Object System.Windows.Forms.CheckBox
    $lockCheckBox.Text = 'Zamknout polohu okna (nepůjde přetáhnout)'
    $lockCheckBox.Location = New-Object System.Drawing.Point(20, 198)
    $lockCheckBox.Size = New-Object System.Drawing.Size(380, 26)
    $lockCheckBox.Checked = $script:Settings.LockPosition

    $newsSourcesPanel = New-NewsSourcesEditor -Feeds @($config.newsFeeds)
    $newsSourcesPanel.Location = New-Object System.Drawing.Point(20, 238)

    $saveButton = New-Object System.Windows.Forms.Button
    $saveButton.Text = 'Uložit'
    $saveButton.Location = New-Object System.Drawing.Point(180, 428)
    $saveButton.Size = New-Object System.Drawing.Size(105, 34)

    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = 'Zrušit'
    $cancelButton.Location = New-Object System.Drawing.Point(295, 428)
    $cancelButton.Size = New-Object System.Drawing.Size(105, 34)
    $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $applyDialogColors = {
        $dialog.BackColor = $script:Palette.FormBack
        $monitorComboBox.BackColor = $script:Palette.FormBack
        foreach ($control in @($autostartCheckBox, $themeLabel, $monitorLabel, $monitorComboBox, $lockCheckBox) + $themeButtons) {
            $control.ForeColor = $script:Palette.TextPrimary
        }
        Update-NewsSourcesEditorColors
        foreach ($button in $saveButton, $cancelButton) {
            $button.BackColor = $script:Palette.ButtonBack
            $button.ForeColor = $script:Palette.ButtonText
        }
    }

    foreach ($radio in $themeButtons) {
        $radio.Add_CheckedChanged({
            param($sender, $e)
            if ($sender.Checked) {
                Set-DashboardTheme -Mode (Resolve-ThemeMode -Theme $sender.Tag)
                & $applyDialogColors
            }
        })
    }
    $monitorComboBox.Add_SelectedIndexChanged({
        Move-DashboardToMonitor -Monitor $monitorOptions[$monitorComboBox.SelectedIndex].Id
    })
    $saveButton.Add_Click({
        $previousSettings = $config['settings']
        $previousFeeds = $config['newsFeeds']
        try {
            $newSettings = @{
                Theme = [string]($themeButtons | Where-Object { $_.Checked } | Select-Object -First 1).Tag
                Monitor = $monitorOptions[$monitorComboBox.SelectedIndex].Id
                LockPosition = $lockCheckBox.Checked
            }
            $config['settings'] = [PSCustomObject]@{ theme = $newSettings.Theme; monitor = $newSettings.Monitor; lockPosition = $newSettings.LockPosition }
            $config['newsFeeds'] = @(Get-EditedNewsFeeds)
            Save-DashboardConfig -Config $config -ConfigPath $script:ActiveConfigPath
            $script:Settings = $newSettings
            $previousSettings = $config['settings']
            $previousFeeds = $config['newsFeeds']
            if ($autostartCheckBox.Checked -ne $autostartEnabled) {
                Set-DashboardAutostart -Enabled $autostartCheckBox.Checked
            }
            $dialog.DialogResult = [System.Windows.Forms.DialogResult]::OK
        }
        catch {
            $config['settings'] = $previousSettings
            $config['newsFeeds'] = $previousFeeds
            [System.Windows.Forms.MessageBox]::Show(
                $dialog,
                ("Nastavení se nepodařilo uložit.`n`n{0}" -f $_.Exception.Message),
                'Nastavení',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            ) | Out-Null
        }
    })

    $dialog.Controls.AddRange([System.Windows.Forms.Control[]](@($autostartCheckBox, $themeLabel) + $themeButtons + @($monitorLabel, $monitorComboBox, $lockCheckBox, $newsSourcesPanel, $saveButton, $cancelButton)))
    $dialog.AcceptButton = $saveButton
    $dialog.CancelButton = $cancelButton
    & $applyDialogColors

    if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
        # Motiv mohl být předtím dočasně přepnutý tlačítkem v hlavičce, platí uložená volba.
        Set-DashboardTheme -Mode (Resolve-ThemeMode -Theme $script:Settings.Theme)
        Update-HeaderCursor
        $statusLabel.Text = 'Stav: nastavení uloženo'
    }
    else {
        $form.Location = $originalLocation
        Set-DashboardTheme -Mode $originalMode
    }
    # Mimo větev OK: zdroje jsou uložené i tehdy, když pak selhalo jen spouštění po startu a okno se zrušilo.
    if ((& $getEnabledFeeds) -cne $originalFeeds) {
        Update-NewsSources
    }
    $dialog.Dispose()
}
