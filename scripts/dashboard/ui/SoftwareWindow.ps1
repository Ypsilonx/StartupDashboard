# Okno Software se seznamem aktualizací, jejich kontrolou a výsledkem.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Práce na pozadí je v SoftwareJobs.ps1, dotazy před aktualizací v SoftwareUpgradeFlow.ps1,
# skryté aplikace v SoftwareHidden.ps1.

# Velikost okna a šířky sloupců - uprav podle vlastního vkusu (sloupec Aplikace vyplní zbytek).
$script:SoftwareWindowSize = New-Object System.Drawing.Size(1260, 720)
$script:SoftwareColumns = @(
    @{ Name = 'Name'; Header = 'Aplikace'; Width = 220 }
    @{ Name = 'CurrentVersion'; Header = 'Původní verze'; Width = 125 }
    @{ Name = 'AvailableVersion'; Header = 'Nová verze'; Width = 125 }
    @{ Name = 'Check'; Header = 'Kontrola'; Width = 170 }
    @{ Name = 'Result'; Header = 'Výsledek'; Width = 330 }
    @{ Name = 'LogAction'; Header = ''; Width = 60 }
    @{ Name = 'UpgradeAction'; Header = ''; Width = 110 }
    @{ Name = 'HideAction'; Header = ''; Width = 60 }
)

<#
.SYNOPSIS
Otevře okno Software, nebo přepne na už otevřené.

.DESCRIPTION
Okno je nemodální, takže jde souběžně používat dashboard a obojí minimalizovat.

.OUTPUTS
System.Void
#>
function Show-SoftwareWindow {
    if ($null -ne $script:SoftwareState.Window) {
        $openForm = $script:SoftwareState.Window.Form
        if ($openForm.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) {
            $openForm.WindowState = [System.Windows.Forms.FormWindowState]::Normal
        }
        $openForm.Activate()
        return
    }

    # Paleta se čte při každém otevření, za běhu okna se motiv nepřepíná.
    $palette = Get-DashboardThemePalette -Mode $script:CurrentThemeMode

    $softwareForm = New-Object System.Windows.Forms.Form
    $softwareForm.Text = 'Software - aktualizace'
    $softwareForm.StartPosition = 'CenterScreen'
    $softwareForm.Size = $script:SoftwareWindowSize
    $softwareForm.MinimumSize = New-Object System.Drawing.Size(1000, 560)
    $softwareForm.BackColor = $palette.FormBack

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

    foreach ($column in $script:SoftwareColumns) {
        $gridColumn = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
        $gridColumn.Name = $column.Name
        $gridColumn.HeaderText = $column.Header
        $gridColumn.Width = $column.Width
        if ($column.Name -eq 'Name') {
            $gridColumn.AutoSizeMode = 'Fill'
            $gridColumn.MinimumWidth = $column.Width
        }
        [void]$gridUpdates.Columns.Add($gridColumn)
    }

    $topPanel = New-Object System.Windows.Forms.Panel
    $topPanel.Dock = 'Top'
    $topPanel.Height = 62
    $topPanel.BackColor = $palette.FormBack
    # Šířka musí platit dřív, než se od ní odvodí ukotvení prvků k pravému okraji.
    $topPanel.Width = $softwareForm.ClientSize.Width

    $refreshButton = New-Object System.Windows.Forms.Button
    $refreshButton.Text = 'Obnovit software'
    $refreshButton.Location = New-Object System.Drawing.Point(12, 10)
    $refreshButton.Size = New-Object System.Drawing.Size(140, 30)
    $refreshButton.BackColor = $palette.ButtonBack
    $refreshButton.ForeColor = $palette.ButtonText

    $hiddenButton = New-Object System.Windows.Forms.Button
    $hiddenButton.Location = New-Object System.Drawing.Point(160, 10)
    $hiddenButton.Size = New-Object System.Drawing.Size(105, 30)
    $hiddenButton.BackColor = $palette.ButtonBack
    $hiddenButton.ForeColor = $palette.ButtonText

    $closeWindowButton = New-Object System.Windows.Forms.Button
    $closeWindowButton.Text = 'Zavřít'
    $closeWindowButton.Size = New-Object System.Drawing.Size(100, 30)
    $closeWindowButton.Location = New-Object System.Drawing.Point(($topPanel.Width - 112), 10)
    $closeWindowButton.Anchor = 'Top,Right'
    $closeWindowButton.BackColor = $palette.ButtonBack
    $closeWindowButton.ForeColor = $palette.ButtonText

    $softwareStatusLabel = New-Object System.Windows.Forms.Label
    $softwareStatusLabel.Text = 'Stav: připraveno'
    $softwareStatusLabel.Location = New-Object System.Drawing.Point(280, 12)
    $softwareStatusLabel.Size = New-Object System.Drawing.Size(($topPanel.Width - 410), 22)
    $softwareStatusLabel.Anchor = 'Top,Left,Right'
    $softwareStatusLabel.AutoEllipsis = $true
    $softwareStatusLabel.ForeColor = $palette.TextSecondary

    # Winget na pozadí nehlásí procenta, pruh proto jen ukazuje, že se něco děje. Fáze a čas
    # jsou v řádku aplikace.
    $progressBar = New-Object System.Windows.Forms.ProgressBar
    $progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $progressBar.MarqueeAnimationSpeed = 30
    $progressBar.Location = New-Object System.Drawing.Point(280, 38)
    $progressBar.Size = New-Object System.Drawing.Size(($topPanel.Width - 410), 10)
    $progressBar.Anchor = 'Top,Left,Right'
    $progressBar.Visible = $false

    [void]$topPanel.Controls.Add($refreshButton)
    [void]$topPanel.Controls.Add($hiddenButton)
    [void]$topPanel.Controls.Add($closeWindowButton)
    [void]$topPanel.Controls.Add($softwareStatusLabel)
    [void]$topPanel.Controls.Add($progressBar)
    [void]$softwareForm.Controls.Add($gridUpdates)
    [void]$softwareForm.Controls.Add($topPanel)

    $script:SoftwareState.Window = @{
        Form = $softwareForm
        Grid = $gridUpdates
        StatusLabel = $softwareStatusLabel
        ProgressBar = $progressBar
        RefreshButton = $refreshButton
        HiddenButton = $hiddenButton
        HiddenMenu = New-Object System.Windows.Forms.ContextMenuStrip
        Palette = $palette
    }

    $refreshButton.Add_Click({ Start-SoftwareListJob })
    $hiddenButton.Add_Click({ Show-HiddenUpdatesMenu -Button $script:SoftwareState.Window.HiddenButton -Menu $script:SoftwareState.Window.HiddenMenu })
    $closeWindowButton.Add_Click({ $script:SoftwareState.Window.Form.Close() })
    $gridUpdates.Add_CellContentClick({
        param($sender, $e)
        if ($e.RowIndex -ge 0) {
            Invoke-SoftwareRowAction -Row $sender.Rows[$e.RowIndex] -ColumnName $sender.Columns[$e.ColumnIndex].Name
        }
    })
    $softwareForm.Add_FormClosing({
        param($sender, $e)
        if ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing -and (Test-SoftwareUpgradeRunning)) {
            $answer = [System.Windows.Forms.MessageBox]::Show(
                $sender,
                ("Právě se aktualizuje {0}.`n`nAktualizace poběží dál a výsledek ti oznámí Windows. Zavřít okno?" -f $script:SoftwareState.Upgrade.Name),
                'Software',
                [System.Windows.Forms.MessageBoxButtons]::YesNo,
                [System.Windows.Forms.MessageBoxIcon]::Question
            )
            $e.Cancel = $answer -ne [System.Windows.Forms.DialogResult]::Yes
        }
    })
    $softwareForm.Add_FormClosed({ $script:SoftwareState.Window = $null })

    Update-SoftwareGrid
    $softwareForm.Show()
    if ($null -eq $script:SoftwareState.Job) {
        Start-SoftwareListJob
    }
    else {
        Set-SoftwareBusy -Busy $true -Status $script:SoftwareState.Status
    }
}

<#
.SYNOPSIS
Přepne okno mezi prací a klidem a ukáže stav. Bez otevřeného okna nedělá nic.

.PARAMETER Busy
Jestli právě běží úloha na pozadí.

.PARAMETER Status
Text stavového řádku.

.OUTPUTS
System.Void
#>
function Set-SoftwareBusy {
    param(
        [Parameter(Mandatory = $true)]
        [bool]$Busy,

        [Parameter(Mandatory = $true)]
        [string]$Status
    )

    $window = $script:SoftwareState.Window
    if ($null -eq $window) {
        return
    }

    $window.StatusLabel.Text = $Status
    $window.ProgressBar.Visible = $Busy
    $window.RefreshButton.Enabled = -not $Busy
    $hiddenCount = @(Get-HiddenUpdates).Count
    $window.HiddenButton.Text = 'Skryté ({0})' -f $hiddenCount
    $window.HiddenButton.Enabled = -not $Busy -and $hiddenCount -gt 0
    foreach ($row in $window.Grid.Rows) {
        if ($row.Cells['UpgradeAction'] -is [System.Windows.Forms.DataGridViewButtonCell]) {
            $row.Cells['UpgradeAction'].Value = if ($Busy) { 'Čekej…' } else { 'Upgradovat' }
        }
    }
}

<#
.SYNOPSIS
Přidá řádek do tabulky aktualizací.

.PARAMETER Item
Položka seznamu.

.PARAMETER CanUpgrade
Jestli má řádek mít tlačítko Upgradovat.

.OUTPUTS
System.Void
#>
function Add-SoftwareRow {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Item,

        [Parameter(Mandatory = $true)]
        [bool]$CanUpgrade
    )

    $grid = $script:SoftwareState.Window.Grid
    $row = $grid.Rows[$grid.Rows.Add()]
    $row.Tag = $Item
    $row.Cells['Name'].Value = [string]$Item.Name
    $row.Cells['CurrentVersion'].Value = [string]$Item.CurrentVersion
    $row.Cells['AvailableVersion'].Value = [string]$Item.AvailableVersion

    if ($CanUpgrade) {
        $row.Cells['Check'].Value = if ($null -ne $Item.Check) { $Item.Check.Text } else { 'Nelze ověřit' }
        if ($null -eq $Item.Check -or $Item.Check.State -ne 'Ok') {
            $row.Cells['Check'].Style.ForeColor = [System.Drawing.Color]::DarkOrange
        }
        $row.Cells['UpgradeAction'] = New-Object System.Windows.Forms.DataGridViewButtonCell
        $row.Cells['UpgradeAction'].Value = 'Upgradovat'
        $row.Cells['HideAction'] = New-Object System.Windows.Forms.DataGridViewButtonCell
        $row.Cells['HideAction'].Value = 'Skrýt'
        $row.Cells['HideAction'].ToolTipText = 'Nenabízet aktualizace této aplikace'
    }

    $result = $script:SoftwareState.Results[$Item.Id]
    if ($null -ne $result) {
        $row.Cells['Result'].Value = $result.Text
        $row.Cells['Result'].ToolTipText = $result.Text
        $row.Cells['Result'].Style.ForeColor = switch ($result.Kind) {
            'Success' { [System.Drawing.Color]::SeaGreen }
            'Warning' { [System.Drawing.Color]::DarkOrange }
            default { [System.Drawing.Color]::IndianRed }
        }
        if ($result.LogPath -ne '') {
            $row.Cells['LogAction'] = New-Object System.Windows.Forms.DataGridViewButtonCell
            $row.Cells['LogAction'].Value = 'Log'
        }
    }
}

<#
.SYNOPSIS
Překreslí tabulku podle SoftwareState. Bez otevřeného okna nedělá nic.

.OUTPUTS
System.Void
#>
function Update-SoftwareGrid {
    if ($null -eq $script:SoftwareState.Window) {
        return
    }

    $grid = $script:SoftwareState.Window.Grid
    $grid.Rows.Clear()

    # Aktualizované aplikace už winget nevrací; jejich výsledek má zůstat vidět, proto jdou nahoru.
    $listedIds = @($script:SoftwareState.Items | ForEach-Object Id)
    foreach ($result in $script:SoftwareState.Results.Values) {
        if ($result.Item.Id -notin $listedIds) {
            Add-SoftwareRow -Item $result.Item -CanUpgrade $false
        }
    }
    foreach ($item in $script:SoftwareState.Items | Where-Object { -not (Test-UpdateHidden -Id $_.Id) }) {
        Add-SoftwareRow -Item $item -CanUpgrade $true
    }
    $grid.ClearSelection()
}

<#
.SYNOPSIS
Ukáže průběžný text ve sloupci Výsledek.

.PARAMETER Id
Identifikátor aplikace.

.PARAMETER Text
Text průběhu.

.OUTPUTS
System.Void
#>
function Set-SoftwareRowResult {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id,

        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    if ($null -eq $script:SoftwareState.Window) {
        return
    }
    foreach ($row in $script:SoftwareState.Window.Grid.Rows) {
        if ($row.Tag.Id -eq $Id) {
            $row.Cells['Result'].Style.ForeColor = $script:SoftwareState.Window.Palette.GridText
            $row.Cells['Result'].Value = $Text
        }
    }
}

<#
.SYNOPSIS
Obslouží kliknutí na tlačítko v řádku (Log, Upgradovat nebo Skrýt).

.PARAMETER Row
Řádek tabulky.

.PARAMETER ColumnName
Název sloupce, do kterého se kliklo.

.OUTPUTS
System.Void
#>
function Invoke-SoftwareRowAction {
    param(
        [Parameter(Mandatory = $true)]
        [System.Windows.Forms.DataGridViewRow]$Row,

        [Parameter(Mandatory = $true)]
        [string]$ColumnName
    )

    $item = $Row.Tag
    if ($Row.Cells[$ColumnName] -isnot [System.Windows.Forms.DataGridViewButtonCell]) {
        return
    }

    if ($ColumnName -eq 'LogAction') {
        $logPath = $script:SoftwareState.Results[$item.Id].LogPath
        if (Test-Path -LiteralPath $logPath) {
            Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $logPath)
        }
        else {
            $script:SoftwareState.Window.StatusLabel.Text = 'Stav: log už neexistuje'
        }
        return
    }

    if ($null -ne $script:SoftwareState.Job) {
        return
    }
    if ($ColumnName -eq 'HideAction') {
        Set-UpdateHidden -Id $item.Id -Name $item.Name -Hidden $true
    }
    else {
        Start-SoftwareCheckJob -Item $item
    }
}
