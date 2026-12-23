# Okno Nastavení: spouštění po startu Windows, motiv a krytí (průhlednost) okna.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje $form, $config, $script:ActiveConfigPath a $script:Settings.

<#
.SYNOPSIS
Otevře Nastavení. Změny vzhledu se ukazují hned na dashboardu, Zrušit je vrátí.

.OUTPUTS
System.Void
#>
function Show-SettingsWindow {
    $originalMode = $script:CurrentThemeMode
    $originalOpacity = $form.Opacity
    $autostartEnabled = Test-DashboardAutostart

    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Nastavení'
    $dialog.StartPosition = 'CenterParent'
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.ShowInTaskbar = $false
    $dialog.ClientSize = New-Object System.Drawing.Size(420, 290)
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

    $opacityLabel = New-Object System.Windows.Forms.Label
    $opacityLabel.Text = 'Krytí okna'
    $opacityLabel.Location = New-Object System.Drawing.Point(20, 164)
    $opacityLabel.Size = New-Object System.Drawing.Size(100, 24)

    $opacityValueLabel = New-Object System.Windows.Forms.Label
    $opacityValueLabel.Location = New-Object System.Drawing.Point(350, 164)
    $opacityValueLabel.Size = New-Object System.Drawing.Size(60, 24)

    # Pod 50 % by okno nešlo přečíst ani najít (spodní mez hlídá i Get-DashboardSettings).
    $opacityBar = New-Object System.Windows.Forms.TrackBar
    $opacityBar.Minimum = 50
    $opacityBar.Maximum = 100
    $opacityBar.TickFrequency = 10
    $opacityBar.LargeChange = 5
    $opacityBar.Location = New-Object System.Drawing.Point(124, 160)
    $opacityBar.Size = New-Object System.Drawing.Size(224, 45)
    $opacityBar.Value = [int][Math]::Round($script:Settings.Opacity * 100)
    $opacityValueLabel.Text = '{0} %' -f $opacityBar.Value

    $saveButton = New-Object System.Windows.Forms.Button
    $saveButton.Text = 'Uložit'
    $saveButton.Location = New-Object System.Drawing.Point(180, 236)
    $saveButton.Size = New-Object System.Drawing.Size(105, 34)

    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = 'Zrušit'
    $cancelButton.Location = New-Object System.Drawing.Point(295, 236)
    $cancelButton.Size = New-Object System.Drawing.Size(105, 34)
    $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $applyDialogColors = {
        $dialog.BackColor = $script:Palette.FormBack
        $opacityBar.BackColor = $script:Palette.FormBack
        foreach ($control in @($autostartCheckBox, $themeLabel, $opacityLabel, $opacityValueLabel) + $themeButtons) {
            $control.ForeColor = $script:Palette.TextPrimary
        }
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
    $opacityBar.Add_ValueChanged({
        $opacityValueLabel.Text = '{0} %' -f $opacityBar.Value
        $form.Opacity = $opacityBar.Value / 100
    })
    $saveButton.Add_Click({
        try {
            $newSettings = @{
                Theme = [string]($themeButtons | Where-Object { $_.Checked } | Select-Object -First 1).Tag
                Opacity = $opacityBar.Value / 100
            }
            if ($autostartCheckBox.Checked -ne $autostartEnabled) {
                Set-DashboardAutostart -Enabled $autostartCheckBox.Checked
            }
            $config['settings'] = [PSCustomObject]@{ theme = $newSettings.Theme; opacity = $newSettings.Opacity }
            Save-DashboardConfig -Config $config -ConfigPath $script:ActiveConfigPath
            $script:Settings = $newSettings
            $dialog.DialogResult = [System.Windows.Forms.DialogResult]::OK
        }
        catch {
            [System.Windows.Forms.MessageBox]::Show(
                $dialog,
                ("Nastavení se nepodařilo uložit.`n`n{0}" -f $_.Exception.Message),
                'Nastavení',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            ) | Out-Null
        }
    })

    $dialog.Controls.AddRange([System.Windows.Forms.Control[]](@($autostartCheckBox, $themeLabel) + $themeButtons + @($opacityLabel, $opacityBar, $opacityValueLabel, $saveButton, $cancelButton)))
    $dialog.AcceptButton = $saveButton
    $dialog.CancelButton = $cancelButton
    & $applyDialogColors

    if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
        # Motiv mohl být předtím dočasně přepnutý tlačítkem v hlavičce, platí uložená volba.
        Set-DashboardTheme -Mode (Resolve-ThemeMode -Theme $script:Settings.Theme)
        $statusLabel.Text = 'Stav: nastavení uloženo'
    }
    else {
        $form.Opacity = $originalOpacity
        Set-DashboardTheme -Mode $originalMode
    }
    $dialog.Dispose()
}
