# Světlý/tmavý motiv: detekce, palety barev a jejich použití na hlavní okno.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.

<#
.SYNOPSIS
Zjistí aktuálně nastavený motiv aplikací ve Windows (světlý/tmavý).

.OUTPUTS
System.String - 'Dark' nebo 'Light'. Při chybě čtení registru (starší Windows apod.) vrací 'Light'.
#>
function Get-SystemThemePreference {
    try {
        $value = Get-ItemPropertyValue -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name 'AppsUseLightTheme' -ErrorAction Stop
        if ($value -eq 0) {
            return 'Dark'
        }
        return 'Light'
    }
    catch {
        return 'Light'
    }
}

<#
.SYNOPSIS
Vrátí sadu barev pro zadaný motiv dashboardu.

.PARAMETER Mode
'Light' nebo 'Dark'.

.OUTPUTS
System.Collections.Hashtable
#>
function Get-DashboardThemePalette {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Light', 'Dark')]
        [string]$Mode
    )

    if ($Mode -eq 'Dark') {
        return @{
            FormBack       = [System.Drawing.Color]::FromArgb(30, 32, 36)
            SurfaceAlt     = [System.Drawing.Color]::FromArgb(44, 47, 53)
            TextPrimary    = [System.Drawing.Color]::FromArgb(232, 235, 240)
            TextSecondary  = [System.Drawing.Color]::FromArgb(188, 194, 204)
            TextMuted      = [System.Drawing.Color]::FromArgb(150, 157, 168)
            GridBack       = [System.Drawing.Color]::FromArgb(40, 43, 48)
            GridText       = [System.Drawing.Color]::FromArgb(228, 231, 236)
            GridHeaderBack = [System.Drawing.Color]::FromArgb(56, 60, 68)
            GridHeaderText = [System.Drawing.Color]::FromArgb(232, 235, 240)
            GridLine       = [System.Drawing.Color]::FromArgb(64, 68, 76)
            ButtonBack     = [System.Drawing.Color]::FromArgb(58, 62, 70)
            ButtonText     = [System.Drawing.Color]::FromArgb(232, 235, 240)
        }
    }

    return @{
        FormBack       = [System.Drawing.Color]::FromArgb(242, 246, 251)
        SurfaceAlt     = [System.Drawing.Color]::FromArgb(236, 244, 253)
        TextPrimary    = [System.Drawing.Color]::FromArgb(25, 54, 93)
        TextSecondary  = [System.Drawing.Color]::FromArgb(47, 73, 107)
        TextMuted      = [System.Drawing.Color]::FromArgb(77, 95, 120)
        GridBack       = [System.Drawing.Color]::White
        GridText       = [System.Drawing.Color]::Black
        GridHeaderBack = [System.Drawing.Color]::FromArgb(230, 236, 245)
        GridHeaderText = [System.Drawing.Color]::FromArgb(25, 54, 93)
        GridLine       = [System.Drawing.Color]::FromArgb(210, 218, 228)
        ButtonBack     = [System.Drawing.Color]::FromArgb(240, 243, 247)
        ButtonText     = [System.Drawing.Color]::Black
    }
}

<#
.SYNOPSIS
Převede volbu motivu z nastavení na konkrétní motiv.

.PARAMETER Theme
'System', 'Light' nebo 'Dark'.

.OUTPUTS
System.String - 'Light' nebo 'Dark'.
#>
function Resolve-ThemeMode {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Theme
    )

    if ($Theme -eq 'System') {
        return Get-SystemThemePreference
    }
    return $Theme
}

<#
.SYNOPSIS
Přepne motiv hlavního okna.

.PARAMETER Mode
'Light' nebo 'Dark'.

.OUTPUTS
System.Void
#>
function Set-DashboardTheme {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Mode
    )

    $script:CurrentThemeMode = $Mode
    $script:Palette = Get-DashboardThemePalette -Mode $Mode
    $themeToggleButton.Text = if ($Mode -eq 'Dark') { '☾' } else { '☀' }
    & $applyDashboardTheme
}

# Znovu aplikuje aktuální paletu ($script:Palette) na všechny hlavní ovládací prvky okna -
# volá se jednou při startu a pak znovu při každém přepnutí motivu tlačítkem ☀/☾ v hlavičce.
# Hlavička (modrý gradient nahoře) se záměrně nemění, je to pevný brand prvek v obou motivech.
$applyDashboardTheme = {
    $form.BackColor = $script:Palette.FormBack
    $mainPanel.BackColor = $script:Palette.FormBack

    $weatherGroup.ForeColor = $script:Palette.TextPrimary
    $newsGroup.ForeColor = $script:Palette.TextPrimary

    $weatherCurrentPanel.BackColor = $script:Palette.SurfaceAlt
    $lblTemp.ForeColor = $script:Palette.TextPrimary
    $lblCondition.ForeColor = $script:Palette.TextSecondary
    $lblTime.ForeColor = $script:Palette.TextMuted

    $weatherDetails.BackColor = $script:Palette.SurfaceAlt
    $weatherDetails.ForeColor = $script:Palette.TextSecondary

    $forecastGrid.BackgroundColor = $script:Palette.GridBack
    $forecastGrid.GridColor = $script:Palette.GridLine
    $forecastGrid.DefaultCellStyle.BackColor = $script:Palette.GridBack
    $forecastGrid.DefaultCellStyle.ForeColor = $script:Palette.GridText
    $forecastGrid.DefaultCellStyle.SelectionBackColor = $script:Palette.GridBack
    $forecastGrid.DefaultCellStyle.SelectionForeColor = $script:Palette.GridText
    $forecastGrid.ColumnHeadersDefaultCellStyle.BackColor = $script:Palette.GridHeaderBack
    $forecastGrid.ColumnHeadersDefaultCellStyle.ForeColor = $script:Palette.GridHeaderText
    $forecastGrid.Invalidate()

    Update-SideBarColors
    Update-GamesColors
    Update-MediaColors
    $appsGroup.ForeColor = $script:Palette.TextPrimary
    $appsHintLabel.ForeColor = $script:Palette.TextSecondary
    $addQuickAppButton.BackColor = $script:Palette.ButtonBack
    $addQuickAppButton.ForeColor = $script:Palette.ButtonText

    $newsList.BackColor = $script:Palette.GridBack
    $newsList.ForeColor = $script:Palette.GridText
    $newsPreviewPanel.BackColor = $script:Palette.SurfaceAlt
    $newsPreviewLabel.ForeColor = $script:Palette.TextSecondary
    $filterLabel.ForeColor = $script:Palette.TextSecondary
    $allSourcesCheckBox.ForeColor = $script:Palette.TextSecondary
    foreach ($sourceCheckBox in $sourceFilterCheckBoxes) {
        $sourceCheckBox.ForeColor = $script:Palette.TextSecondary
    }
    $openNewsButton.BackColor = $script:Palette.ButtonBack
    $openNewsButton.ForeColor = $script:Palette.ButtonText
    $refreshNewsButton.BackColor = $script:Palette.ButtonBack
    $refreshNewsButton.ForeColor = $script:Palette.ButtonText

    $openSystemButton.BackColor = $script:Palette.ButtonBack
    $openSystemButton.ForeColor = $script:Palette.ButtonText
    $openSoftwareButton.BackColor = $script:Palette.ButtonBack
    $openSoftwareButton.ForeColor = $script:Palette.ButtonText
    $refreshAllButton.BackColor = $script:Palette.ButtonBack
    $refreshAllButton.ForeColor = $script:Palette.ButtonText
    $closeButton.BackColor = $script:Palette.ButtonBack
    $closeButton.ForeColor = $script:Palette.ButtonText

    # Barva textu položek zpráv se čte v $renderNewsList a hover handlerech ze script-scope
    # proměnné - stačí ji přepsat a seznam překreslit, ať se zpětně obarví i stávající řádky.
    $script:NewsRowTextColor = $script:Palette.GridText
    & $renderNewsList
    & $renderQuickApps
}
