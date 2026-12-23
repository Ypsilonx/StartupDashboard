# Postranní pruh ikon: přepíná panely v pravé části okna, vždy je vidět právě jeden.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1. Vyžaduje $script:Palette.
# Panely se skládají jednou a pak se jen ukazují a schovávají, takže si drží výběr i posunutí.

# Šířka pruhu a výška jedné ikony (px).
$script:SideBarWidth = 52
$script:SideBarButtonHeight = 48

$script:SidePanels = [ordered]@{}   # Id -> @{ Button; Control; Load; IsOpened }
$script:ActiveSidePanel = ''

$sidePanelHost = New-Object System.Windows.Forms.Panel
$sidePanelHost.Dock = 'Fill'
$sidePanelHost.Margin = New-Object System.Windows.Forms.Padding(3)
$sidePanelHost.BackColor = [System.Drawing.Color]::Transparent

$sideBar = New-Object System.Windows.Forms.FlowLayoutPanel
$sideBar.Dock = 'Fill'
$sideBar.FlowDirection = 'TopDown'
$sideBar.WrapContents = $false
$sideBar.Margin = New-Object System.Windows.Forms.Padding(0)
# Horní odsazení srovná první ikonu s horním okrajem rámečku panelu.
$sideBar.Padding = New-Object System.Windows.Forms.Padding(0, 10, 0, 0)
$sideBar.BackColor = [System.Drawing.Color]::Transparent

$sideBarToolTip = New-Object System.Windows.Forms.ToolTip

<#
.SYNOPSIS
Přidá panel a jeho ikonu do postranního pruhu.

.PARAMETER Id
Označení panelu pro Show-SidePanel.

.PARAMETER Title
Název v bublině po najetí myší.

.PARAMETER Icon
Znak z písma Segoe MDL2 Assets (součást Windows).

.PARAMETER Control
Obsah panelu.

.PARAMETER Load
Volitelné načtení obsahu. Zavolá se až při prvním otevření, aby nezdržovalo start, a pak při
obnovení dashboardu. Pomalou práci musí spustit na pozadí.

.OUTPUTS
System.Void
#>
function Add-SidePanel {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id,

        [Parameter(Mandatory = $true)]
        [string]$Title,

        [Parameter(Mandatory = $true)]
        [string]$Icon,

        [Parameter(Mandatory = $true)]
        [System.Windows.Forms.Control]$Control,

        [Parameter()]
        [scriptblock]$Load = {}
    )

    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Icon
    $button.AccessibleName = $Title
    $button.Tag = $Id
    $button.Font = New-Object System.Drawing.Font('Segoe MDL2 Assets', 15)
    $button.Size = New-Object System.Drawing.Size($script:SideBarWidth, $script:SideBarButtonHeight)
    $button.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 4)
    $button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $button.FlatAppearance.BorderSize = 0
    $button.Cursor = [System.Windows.Forms.Cursors]::Hand
    $button.Add_Click({
        param($sender, $e)
        Show-SidePanel -Id $sender.Tag
    })
    $button.Add_Paint({
        param($sender, $e)
        if ($sender.Tag -eq $script:ActiveSidePanel) {
            $accentBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(54, 118, 189))
            $e.Graphics.FillRectangle($accentBrush, 0, 0, 4, $sender.Height)
            $accentBrush.Dispose()
        }
    })
    $sideBarToolTip.SetToolTip($button, $Title)

    $Control.Dock = 'Fill'
    $Control.Visible = $false
    [void]$sidePanelHost.Controls.Add($Control)
    [void]$sideBar.Controls.Add($button)
    $script:SidePanels[$Id] = @{ Button = $button; Control = $Control; Load = $Load; IsOpened = $false }
}

<#
.SYNOPSIS
Ukáže zvolený panel místo dosavadního. Pro už otevřený panel neudělá nic.

.PARAMETER Id
Označení panelu z Add-SidePanel.

.OUTPUTS
System.Void
#>
function Show-SidePanel {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id
    )

    if ($Id -eq $script:ActiveSidePanel) {
        return
    }

    $script:ActiveSidePanel = $Id
    $sidePanelHost.SuspendLayout()
    foreach ($key in $script:SidePanels.Keys) {
        $script:SidePanels[$key].Control.Visible = $key -eq $Id
    }
    $sidePanelHost.ResumeLayout()
    Update-SideBarColors

    $panel = $script:SidePanels[$Id]
    if (-not $panel.IsOpened) {
        $panel.IsOpened = $true
        & $panel.Load
    }
}

<#
.SYNOPSIS
Znovu načte obsah panelů, které už byly otevřené.

.OUTPUTS
System.Void
#>
function Update-OpenedSidePanels {
    foreach ($panel in @($script:SidePanels.Values)) {
        if ($panel.IsOpened) {
            & $panel.Load
        }
    }
}

<#
.SYNOPSIS
Obarví ikony podle motivu a zvýrazní aktivní panel.

.OUTPUTS
System.Void
#>
function Update-SideBarColors {
    foreach ($key in $script:SidePanels.Keys) {
        $button = $script:SidePanels[$key].Button
        $isActive = $key -eq $script:ActiveSidePanel
        $button.BackColor = if ($isActive) { $script:Palette.GridHeaderBack } else { $script:Palette.FormBack }
        $button.ForeColor = if ($isActive) { $script:Palette.TextPrimary } else { $script:Palette.TextMuted }
        $button.Invalidate()
    }
}
