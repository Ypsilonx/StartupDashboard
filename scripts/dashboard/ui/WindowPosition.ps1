# Umístění hlavního okna na zvolený monitor.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1. Vyžaduje $form.

<#
.SYNOPSIS
Vypíše monitory pro výběr v Nastavení.

.PARAMETER Selected
Uložená volba. Monitor, který se mezitím stal hlavním, se vybere jako 'Primary'. Když ten monitor není připojený, zůstane v nabídce, aby ji uložení nepřepsalo.

.OUTPUTS
System.Object[] s vlastnostmi Id ('Primary' nebo název zařízení Windows) a Text.
#>
function Get-MonitorOptions {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Selected
    )

    $primary = [System.Windows.Forms.Screen]::PrimaryScreen
    $options = @([PSCustomObject]@{ Id = 'Primary'; Text = 'Hlavní monitor ({0}×{1})' -f $primary.Bounds.Width, $primary.Bounds.Height })
    foreach ($screen in [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary }) {
        $side = if ($screen.Bounds.Right -le $primary.Bounds.Left) { 'vlevo' }
            elseif ($screen.Bounds.Left -ge $primary.Bounds.Right) { 'vpravo' }
            elseif ($screen.Bounds.Bottom -le $primary.Bounds.Top) { 'nahoře' }
            else { 'dole' }
        $options += [PSCustomObject]@{ Id = $screen.DeviceName; Text = 'Monitor {0} ({1}×{2})' -f $side, $screen.Bounds.Width, $screen.Bounds.Height }
    }
    if ($Selected -notin $options.Id -and $Selected -ne $primary.DeviceName) {
        $options += [PSCustomObject]@{ Id = $Selected; Text = 'Nepřipojený monitor' }
    }
    return $options
}

<#
.SYNOPSIS
Umístí okno doprostřed zvoleného monitoru. Když není připojený, použije hlavní.

.PARAMETER Monitor
'Primary' nebo název zařízení Windows (např. \\.\DISPLAY2).

.OUTPUTS
System.Void
#>
function Move-DashboardToMonitor {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Monitor
    )

    $screen = [System.Windows.Forms.Screen]::AllScreens | Where-Object { $_.DeviceName -eq $Monitor } | Select-Object -First 1
    if ($null -eq $screen) {
        $screen = [System.Windows.Forms.Screen]::PrimaryScreen
    }
    $area = $screen.WorkingArea
    # Na menším monitoru než okno musí zůstat vidět hlavička, proto se nejde nad horní levý roh.
    $x = $area.X + [Math]::Max(0, [int](($area.Width - $form.Width) / 2))
    $y = $area.Y + [Math]::Max(0, [int](($area.Height - $form.Height) / 2))
    $form.Location = New-Object System.Drawing.Point($x, $y)
}
