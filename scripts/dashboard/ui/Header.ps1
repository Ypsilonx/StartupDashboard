# Hlavička okna: titulek, stavový řádek, ovládací tlačítka a tažení okna.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje $form.

$headerPanel = New-Object System.Windows.Forms.Panel
$headerPanel.Dock = 'Top'
$headerPanel.Height = 100

$headerPanel.Add_Paint({
    param($sender, $e)

    $rect = $sender.ClientRectangle
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(24, 66, 125),
        [System.Drawing.Color]::FromArgb(54, 118, 189),
        0
    )
    $e.Graphics.FillRectangle($brush, $rect)
    $brush.Dispose()

    $e.Graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $sunBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 201, 66))
    $cloudBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(224, 235, 248))
    # Kresba je vlevo od řady ovládacích tlačítek.
    $right = $rect.Width - 130
    $e.Graphics.FillEllipse($sunBrush, $right - 108, 14, 60, 60)
    $e.Graphics.FillEllipse($cloudBrush, $right - 155, 44, 58, 30)
    $e.Graphics.FillEllipse($cloudBrush, $right - 120, 38, 66, 34)
    $sunBrush.Dispose()
    $cloudBrush.Dispose()
})

$titleLabel = New-Object System.Windows.Forms.Label
$titleLabel.Text = 'Můj startup dashboard'
$titleLabel.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 18)
$titleLabel.ForeColor = [System.Drawing.Color]::White
$titleLabel.BackColor = [System.Drawing.Color]::Transparent
$titleLabel.Location = New-Object System.Drawing.Point(16, 14)
$titleLabel.Size = New-Object System.Drawing.Size(400, 34)

$subtitleLabel = New-Object System.Windows.Forms.Label
$subtitleLabel.Text = 'Počasí, předpověď, zprávy, systém a software na jednom místě'
$subtitleLabel.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$subtitleLabel.ForeColor = [System.Drawing.Color]::FromArgb(221, 236, 255)
$subtitleLabel.BackColor = [System.Drawing.Color]::Transparent
$subtitleLabel.Location = New-Object System.Drawing.Point(18, 50)
$subtitleLabel.Size = New-Object System.Drawing.Size(680, 24)

$statusLabel = New-Object System.Windows.Forms.Label
$statusLabel.Text = 'Stav: připraveno'
$statusLabel.AutoSize = $false
$statusLabel.BackColor = [System.Drawing.Color]::Transparent
$statusLabel.ForeColor = [System.Drawing.Color]::FromArgb(221, 236, 255)
$statusLabel.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$statusLabel.Location = New-Object System.Drawing.Point(18, 72)
$statusLabel.Size = New-Object System.Drawing.Size(760, 20)

# Vlastní ovládací tlačítka (bez systémového rámečku chybí Windows titulek s min/close).
# Pozor: nejde je umisťovat na pevné X - headerPanel je zúžený o Padding(14) na $mainPanel,
# takže reálná šířka není 1260, ale ~1232. Proto FlowLayoutPanel dokovaný doprava, který se
# šířce vždy přizpůsobí sám, místo ručního výpočtu souřadnic.
$headerControlsPanel = New-Object System.Windows.Forms.FlowLayoutPanel
$headerControlsPanel.Dock = 'Right'
$headerControlsPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
$headerControlsPanel.WrapContents = $false
$headerControlsPanel.AutoSize = $true
$headerControlsPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
$headerControlsPanel.BackColor = [System.Drawing.Color]::Transparent
$headerControlsPanel.Padding = New-Object System.Windows.Forms.Padding(0, 12, 12, 0)

$minimizeButton = New-Object System.Windows.Forms.Button
$minimizeButton.Text = '–'
$minimizeButton.Font = New-Object System.Drawing.Font('Segoe UI', 11)
$minimizeButton.ForeColor = [System.Drawing.Color]::White
$minimizeButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$minimizeButton.FlatAppearance.BorderSize = 0
$minimizeButton.BackColor = [System.Drawing.Color]::FromArgb(54, 118, 189)
$minimizeButton.Size = New-Object System.Drawing.Size(30, 26)
$minimizeButton.Margin = New-Object System.Windows.Forms.Padding(4, 0, 0, 0)
$minimizeButton.Cursor = [System.Windows.Forms.Cursors]::Hand

$headerCloseButton = New-Object System.Windows.Forms.Button
$headerCloseButton.Text = '✕'
$headerCloseButton.Font = New-Object System.Drawing.Font('Segoe UI', 11)
$headerCloseButton.ForeColor = [System.Drawing.Color]::White
$headerCloseButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$headerCloseButton.FlatAppearance.BorderSize = 0
$headerCloseButton.BackColor = [System.Drawing.Color]::FromArgb(200, 60, 60)
$headerCloseButton.Size = New-Object System.Drawing.Size(30, 26)
$headerCloseButton.Cursor = [System.Windows.Forms.Cursors]::Hand

# Ruční přepínač motivu - ikona ukazuje AKTUÁLNĚ aktivní režim (☀ světlý / ☾ tmavý), klik přepne.
$themeToggleButton = New-Object System.Windows.Forms.Button
$themeToggleButton.Font = New-Object System.Drawing.Font('Segoe UI', 11)
$themeToggleButton.ForeColor = [System.Drawing.Color]::White
$themeToggleButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$themeToggleButton.FlatAppearance.BorderSize = 0
$themeToggleButton.BackColor = [System.Drawing.Color]::FromArgb(54, 118, 189)
$themeToggleButton.Size = New-Object System.Drawing.Size(30, 26)
$themeToggleButton.Margin = New-Object System.Windows.Forms.Padding(4, 0, 0, 0)
$themeToggleButton.Cursor = [System.Windows.Forms.Cursors]::Hand
$themeToggleButton.Text = if ($script:CurrentThemeMode -eq 'Dark') { '☾' } else { '☀' }

$settingsButton = New-Object System.Windows.Forms.Button
$settingsButton.Text = '⚙'
$settingsButton.Font = New-Object System.Drawing.Font('Segoe UI', 11)
$settingsButton.ForeColor = [System.Drawing.Color]::White
$settingsButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$settingsButton.FlatAppearance.BorderSize = 0
$settingsButton.BackColor = [System.Drawing.Color]::FromArgb(54, 118, 189)
$settingsButton.Size = New-Object System.Drawing.Size(30, 26)
$settingsButton.Margin = New-Object System.Windows.Forms.Padding(4, 0, 0, 0)
$settingsButton.Cursor = [System.Windows.Forms.Cursors]::Hand

$minimizeButton.Add_Click({ $form.WindowState = [System.Windows.Forms.FormWindowState]::Minimized })
$headerCloseButton.Add_Click({ $form.Close() })
$themeToggleButton.Add_Click({
    # Jen do zavření dashboardu, trvalá volba je v Nastavení.
    Set-DashboardTheme -Mode $(if ($script:CurrentThemeMode -eq 'Dark') { 'Light' } else { 'Dark' })
})
$settingsButton.Add_Click({ Show-SettingsWindow })

# V RightToLeft flow se první přidaný ovládací prvek umístí úplně vpravo - proto Zavřít první.
[void]$headerControlsPanel.Controls.Add($headerCloseButton)
[void]$headerControlsPanel.Controls.Add($minimizeButton)
[void]$headerControlsPanel.Controls.Add($themeToggleButton)
[void]$headerControlsPanel.Controls.Add($settingsButton)

[void]$headerPanel.Controls.Add($titleLabel)
[void]$headerPanel.Controls.Add($subtitleLabel)
[void]$headerPanel.Controls.Add($statusLabel)
[void]$headerPanel.Controls.Add($headerControlsPanel)

# Okno bez rámečku nejde přesouvat systémovým titulkem - tažením za hlavičku (mimo tlačítka)
# přepočítáváme polohu formuláře ručně, bez volání Windows API. Explicitní Capture zajistí,
# že se tažení nepřeruší, i když kurzor při rychlém pohybu na okamžik opustí hlavičku.
$script:IsDraggingWindow = $false
$script:DragCursorStart = New-Object System.Drawing.Point(0, 0)
$script:DragFormStart = New-Object System.Drawing.Point(0, 0)

$beginWindowDrag = {
    param($sender, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left -and -not $script:Settings.LockPosition) {
        $script:IsDraggingWindow = $true
        $script:DragCursorStart = [System.Windows.Forms.Cursor]::Position
        $script:DragFormStart = $form.Location
        $sender.Capture = $true
    }
}
$moveWindowDrag = {
    if ($script:IsDraggingWindow) {
        $cursorNow = [System.Windows.Forms.Cursor]::Position
        $deltaX = $cursorNow.X - $script:DragCursorStart.X
        $deltaY = $cursorNow.Y - $script:DragCursorStart.Y
        $form.Location = New-Object System.Drawing.Point(($script:DragFormStart.X + $deltaX), ($script:DragFormStart.Y + $deltaY))
    }
}
$endWindowDrag = {
    param($sender, $e)
    $script:IsDraggingWindow = $false
    $sender.Capture = $false
}

foreach ($dragSource in @($headerPanel, $titleLabel, $subtitleLabel)) {
    $dragSource.Add_MouseDown($beginWindowDrag)
    $dragSource.Add_MouseMove($moveWindowDrag)
    $dragSource.Add_MouseUp($endWindowDrag)
}

<#
.SYNOPSIS
Nastaví kurzor nad hlavičkou podle toho, jestli je poloha okna zamčená.

.OUTPUTS
System.Void
#>
function Update-HeaderCursor {
    $cursor = if ($script:Settings.LockPosition) { [System.Windows.Forms.Cursors]::Default } else { [System.Windows.Forms.Cursors]::SizeAll }
    foreach ($dragSource in @($headerPanel, $titleLabel, $subtitleLabel)) {
        $dragSource.Cursor = $cursor
    }
}

Update-HeaderCursor
