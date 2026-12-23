# Okno Software se seznamem aktualizací.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.

<#
.SYNOPSIS
Otevře seznam aplikací s dostupnými aktualizacemi a umožní spustit upgrade pro každou z nich.

.OUTPUTS
System.Void
#>
function Show-SoftwareWindow {
    # Okno se otevírá znovu při každém kliknutí, stačí tedy přečíst aktuální paletu jednou při
    # sestavení - na rozdíl od hlavního okna zde nepotřebujeme přepínač měnit za běhu.
    $palette = Get-DashboardThemePalette -Mode $script:CurrentThemeMode

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Software - aktualizace'
    $form.StartPosition = 'CenterParent'
    $form.Size = New-Object System.Drawing.Size(1120, 720)
    $form.MinimumSize = New-Object System.Drawing.Size(900, 560)
    $form.BackColor = $palette.FormBack

    $gridUpdates = New-Object System.Windows.Forms.DataGridView
    $gridUpdates.Dock = 'Fill'
    $gridUpdates.ReadOnly = $true
    $gridUpdates.AutoGenerateColumns = $false
    $gridUpdates.AllowUserToAddRows = $false
    $gridUpdates.AllowUserToDeleteRows = $false
    $gridUpdates.SelectionMode = 'FullRowSelect'
    $gridUpdates.MultiSelect = $false
    $gridUpdates.RowHeadersVisible = $false
    $gridUpdates.AllowUserToResizeRows = $false
    $gridUpdates.AutoSizeColumnsMode = 'None'
    $gridUpdates.BackgroundColor = $palette.GridBack
    $gridUpdates.GridColor = $palette.GridLine
    $gridUpdates.DefaultCellStyle.BackColor = $palette.GridBack
    $gridUpdates.DefaultCellStyle.ForeColor = $palette.GridText
    $gridUpdates.DefaultCellStyle.SelectionBackColor = $palette.GridHeaderBack
    $gridUpdates.DefaultCellStyle.SelectionForeColor = $palette.GridText
    $gridUpdates.ColumnHeadersDefaultCellStyle.BackColor = $palette.GridHeaderBack
    $gridUpdates.ColumnHeadersDefaultCellStyle.ForeColor = $palette.GridHeaderText

    $colId = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colId.Name = 'Id'
    $colId.HeaderText = 'Id'
    $colId.Visible = $false

    $colName = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colName.Name = 'Name'
    $colName.HeaderText = 'Aplikace'
    $colName.AutoSizeMode = 'Fill'
    $colName.MinimumWidth = 240

    $colCurrent = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colCurrent.Name = 'CurrentVersion'
    $colCurrent.HeaderText = 'Původní verze'
    $colCurrent.Width = 140

    $colAvailable = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colAvailable.Name = 'AvailableVersion'
    $colAvailable.HeaderText = 'Nová verze'
    $colAvailable.Width = 140

    $colSource = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colSource.Name = 'Source'
    $colSource.HeaderText = 'Zdroj'
    $colSource.Width = 100

    $colUpgrade = New-Object System.Windows.Forms.DataGridViewButtonColumn
    $colUpgrade.Name = 'UpgradeAction'
    $colUpgrade.HeaderText = ''
    $colUpgrade.Text = 'Upgradovat'
    $colUpgrade.UseColumnTextForButtonValue = $true
    $colUpgrade.Width = 140
    $colUpgrade.FlatStyle = [System.Windows.Forms.FlatStyle]::System

    [void]$gridUpdates.Columns.AddRange([System.Windows.Forms.DataGridViewColumn[]]@(
        $colId,
        $colName,
        $colCurrent,
        $colAvailable,
        $colSource,
        $colUpgrade
    ))

    $topPanel = New-Object System.Windows.Forms.Panel
    $topPanel.Dock = 'Top'
    $topPanel.Height = 62
    $topPanel.BackColor = $palette.FormBack

    $refreshButton = New-Object System.Windows.Forms.Button
    $refreshButton.Text = 'Obnovit software'
    $refreshButton.Location = New-Object System.Drawing.Point(12, 10)
    $refreshButton.Size = New-Object System.Drawing.Size(140, 30)
    $refreshButton.BackColor = $palette.ButtonBack
    $refreshButton.ForeColor = $palette.ButtonText

    $closeButton = New-Object System.Windows.Forms.Button
    $closeButton.Text = 'Zavřít'
    $closeButton.Location = New-Object System.Drawing.Point(990, 10)
    $closeButton.Size = New-Object System.Drawing.Size(100, 30)
    $closeButton.Anchor = 'Top,Right'
    $closeButton.BackColor = $palette.ButtonBack
    $closeButton.ForeColor = $palette.ButtonText

    $statusLabel = New-Object System.Windows.Forms.Label
    $statusLabel.Text = 'Stav: připraveno'
    $statusLabel.Location = New-Object System.Drawing.Point(170, 12)
    $statusLabel.Size = New-Object System.Drawing.Size(810, 22)
    $statusLabel.ForeColor = $palette.TextSecondary

    # Winget vrací výstup až po doběhnutí celého příkazu, takže nejde zjistit reálné procento
    # průběhu - marquee styl aspoň jasně ukáže, že se něco děje, a v jaké fázi (viz statusLabel).
    $progressBar = New-Object System.Windows.Forms.ProgressBar
    $progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $progressBar.MarqueeAnimationSpeed = 30
    $progressBar.Location = New-Object System.Drawing.Point(170, 38)
    $progressBar.Size = New-Object System.Drawing.Size(810, 10)
    $progressBar.Visible = $false

    $refreshUpdates = {
        try {
            $statusLabel.Text = 'Stav: načítám dostupné aktualizace...'
            $progressBar.Visible = $true
            $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor

            $updatesInfo = Get-AvailableSoftwareUpdates

            $gridUpdates.Rows.Clear()
            foreach ($update in $updatesInfo.Updates) {
                $rowIndex = $gridUpdates.Rows.Add()
                $row = $gridUpdates.Rows[$rowIndex]
                $row.Cells['Id'].Value = [string]$update.Id
                $row.Cells['Name'].Value = [string]$update.Name
                $row.Cells['CurrentVersion'].Value = [string]$update.CurrentVersion
                $row.Cells['AvailableVersion'].Value = [string]$update.AvailableVersion
                $row.Cells['Source'].Value = [string]$update.Source
                $row.Cells['UpgradeAction'].Value = 'Upgradovat'
            }

            if ($gridUpdates.Rows.Count -eq 0) {
                $statusLabel.Text = ('Stav: {0}' -f $updatesInfo.Status)
            }
            else {
                $statusLabel.Text = ('Stav: nalezeno {0} aktualizací' -f $gridUpdates.Rows.Count)
            }

            if ($gridUpdates.Columns['Name']) {
                $gridUpdates.Columns['Name'].AutoSizeMode = 'Fill'
            }
        }
        catch {
            $statusLabel.Text = ('Stav: chyba při načítání software - {0}' -f $_.Exception.Message)
            [System.Windows.Forms.MessageBox]::Show(
                ("Nepodařilo se načíst aktualizace software.`n`n{0}" -f $_.Exception.Message),
                'Software',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            ) | Out-Null
        }
        finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
            $progressBar.Visible = $false
            $gridUpdates.ClearSelection()
        }
    }

    $gridUpdates.Add_CellContentClick({
        param($sender, $e)

        if ($e.RowIndex -lt 0) {
            return
        }

        if ($sender.Columns[$e.ColumnIndex].Name -ne 'UpgradeAction') {
            return
        }

        $row = $sender.Rows[$e.RowIndex]
        $appId = [string]$row.Cells['Id'].Value
        $appName = [string]$row.Cells['Name'].Value

        if ([string]::IsNullOrWhiteSpace($appId)) {
            [System.Windows.Forms.MessageBox]::Show(
                'U této aplikace chybí identifikátor pro winget upgrade.',
                'Software',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            ) | Out-Null
            return
        }

        $confirm = [System.Windows.Forms.MessageBox]::Show(
            ('Spustit upgrade pro "{0}"?' -f $appName),
            'Software',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )

        if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) {
            return
        }

        $wingetCmd = Get-Command winget -ErrorAction SilentlyContinue
        if ($null -eq $wingetCmd) {
            [System.Windows.Forms.MessageBox]::Show(
                'winget není k dispozici, upgrade nelze spustit.',
                'Software',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            ) | Out-Null
            return
        }

        try {
            $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
            $progressBar.Visible = $true
            $statusLabel.Text = ('Stav: aktualizuji {0}...' -f $appName)

            $null = & winget upgrade --id $appId --exact --accept-source-agreements --accept-package-agreements 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) {
                throw ('winget vrátil chybový kód {0}' -f $LASTEXITCODE)
            }
            $statusLabel.Text = ('Stav: upgrade pro {0} dokončen' -f $appName)
        }
        catch {
            [System.Windows.Forms.MessageBox]::Show(
                ("Upgrade pro {0} selhal.`n`n{1}" -f $appName, $_.Exception.Message),
                'Software',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            ) | Out-Null
        }
        finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
            & $refreshUpdates
        }
    })

    $refreshAction = {
        & $refreshUpdates
    }

    $refreshButton.Add_Click($refreshAction)
    $closeButton.Add_Click({ $form.Close() })

    [void]$topPanel.Controls.Add($refreshButton)
    [void]$topPanel.Controls.Add($closeButton)
    [void]$topPanel.Controls.Add($statusLabel)
    [void]$topPanel.Controls.Add($progressBar)

    [void]$form.Controls.Add($gridUpdates)
    [void]$form.Controls.Add($topPanel)

    $form.Add_Shown({
        $form.ActiveControl = $refreshButton
    })

    & $refreshAction
    [void]$form.ShowDialog()
}
