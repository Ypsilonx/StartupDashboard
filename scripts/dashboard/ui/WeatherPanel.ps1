# Panel počasí: aktuální stav, podrobnosti a předpověď.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje $location a $quickAppsSection (načíst až po QuickApps.ps1).

<#
.SYNOPSIS
Vrátí ikonu podle kódu počasí z Open-Meteo.

.PARAMETER WeatherCode
Kód počasí, -1 pokud se předpověď nepodařilo načíst.

.OUTPUTS
System.String - 'Sunny', 'Cloudy', 'Rain', 'Snow' nebo 'Unknown'.
#>
function Get-WeatherIconState {
    param(
        [Parameter(Mandatory = $true)]
        [int]$WeatherCode
    )

    if ($WeatherCode -in 0, 1) { return 'Sunny' }
    if ($WeatherCode -in 2, 3, 45, 48) { return 'Cloudy' }
    if ($WeatherCode -in 71, 73, 75, 77, 85, 86) { return 'Snow' }
    if ($WeatherCode -ge 51) { return 'Rain' }
    return 'Unknown'
}

$script:WeatherState = 'Unknown'

$weatherGroup = New-Object System.Windows.Forms.GroupBox
$weatherGroup.Text = ('Počasí a předpověď ({0})' -f $location.name)
$weatherGroup.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$weatherGroup.Dock = 'Fill'
$weatherGroup.BackColor = [System.Drawing.Color]::Transparent

$weatherLayout = New-Object System.Windows.Forms.TableLayoutPanel
$weatherLayout.Dock = 'Fill'
$weatherLayout.BackColor = [System.Drawing.Color]::Transparent
$weatherLayout.RowCount = 4
$weatherLayout.ColumnCount = 1
[void]$weatherLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 110)))
[void]$weatherLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 120)))
[void]$weatherLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 170)))
[void]$weatherLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))

$weatherCurrentPanel = New-Object System.Windows.Forms.Panel
$weatherCurrentPanel.Dock = 'Fill'
$weatherCurrentPanel.BackColor = $script:Palette.SurfaceAlt

$weatherCurrentPanel.Add_Paint({
    param($sender, $e)

    $e.Graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    switch ($script:WeatherState) {
        'Sunny' {
            $sunBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 195, 56))
            $e.Graphics.FillEllipse($sunBrush, 16, 14, 64, 64)
            $sunBrush.Dispose()
        }
        'Cloudy' {
            $cloudBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(184, 203, 223))
            $e.Graphics.FillEllipse($cloudBrush, 22, 30, 34, 24)
            $e.Graphics.FillEllipse($cloudBrush, 43, 26, 40, 30)
            $e.Graphics.FillEllipse($cloudBrush, 68, 34, 26, 18)
            $cloudBrush.Dispose()
        }
        'Rain' {
            $cloudBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(167, 187, 209))
            $rainBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(70, 146, 228))
            $e.Graphics.FillEllipse($cloudBrush, 24, 24, 56, 34)
            $e.Graphics.FillEllipse($cloudBrush, 58, 30, 32, 24)
            $e.Graphics.FillRectangle($rainBrush, 34, 56, 4, 16)
            $e.Graphics.FillRectangle($rainBrush, 48, 56, 4, 16)
            $e.Graphics.FillRectangle($rainBrush, 62, 56, 4, 16)
            $cloudBrush.Dispose()
            $rainBrush.Dispose()
        }
        'Snow' {
            $cloudBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(167, 187, 209))
            $snowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(120, 180, 235))
            $e.Graphics.FillEllipse($cloudBrush, 24, 24, 56, 34)
            $e.Graphics.FillEllipse($cloudBrush, 58, 30, 32, 24)
            $e.Graphics.FillEllipse($snowBrush, 32, 62, 7, 7)
            $e.Graphics.FillEllipse($snowBrush, 47, 68, 7, 7)
            $e.Graphics.FillEllipse($snowBrush, 62, 62, 7, 7)
            $cloudBrush.Dispose()
            $snowBrush.Dispose()
        }
        default {
            $neutralBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(167, 177, 194))
            $e.Graphics.FillEllipse($neutralBrush, 20, 20, 56, 56)
            $neutralBrush.Dispose()
        }
    }
})

$lblTemp = New-Object System.Windows.Forms.Label
$lblTemp.Text = 'Teplota: --'
$lblTemp.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 14)
$lblTemp.ForeColor = $script:Palette.TextPrimary
$lblTemp.Location = New-Object System.Drawing.Point(110, 14)
$lblTemp.Size = New-Object System.Drawing.Size(370, 32)

$lblCondition = New-Object System.Windows.Forms.Label
$lblCondition.Text = 'Stav: --'
$lblCondition.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$lblCondition.ForeColor = $script:Palette.TextSecondary
$lblCondition.Location = New-Object System.Drawing.Point(112, 50)
$lblCondition.Size = New-Object System.Drawing.Size(430, 22)

$lblTime = New-Object System.Windows.Forms.Label
$lblTime.Text = 'Aktualizace: --'
$lblTime.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$lblTime.ForeColor = $script:Palette.TextMuted
$lblTime.Location = New-Object System.Drawing.Point(112, 74)
$lblTime.Size = New-Object System.Drawing.Size(430, 22)

[void]$weatherCurrentPanel.Controls.Add($lblTemp)
[void]$weatherCurrentPanel.Controls.Add($lblCondition)
[void]$weatherCurrentPanel.Controls.Add($lblTime)

$weatherDetails = New-Object System.Windows.Forms.TextBox
$weatherDetails.Multiline = $true
$weatherDetails.ReadOnly = $true
$weatherDetails.ScrollBars = 'Vertical'
$weatherDetails.WordWrap = $false
$weatherDetails.Dock = 'Fill'
$weatherDetails.Font = New-Object System.Drawing.Font('Consolas', 10)
$weatherDetails.HideSelection = $true
$weatherDetails.TabStop = $false
$weatherDetails.Cursor = [System.Windows.Forms.Cursors]::Arrow
$weatherDetails.BackColor = $script:Palette.SurfaceAlt
$weatherDetails.ForeColor = $script:Palette.TextSecondary

# AutoGenerateColumns nefungovalo, protože DataGridView neumí odvodit sloupce z pole
# PSCustomObject (nemá reflexí viditelné CLR vlastnosti) - proto sloupce ručně a řádky
# plníme přes Rows.Add, stejně jako $gridUpdates v Show-SoftwareWindow.
$forecastGrid = New-Object System.Windows.Forms.DataGridView
$forecastGrid.Dock = 'Fill'
$forecastGrid.ReadOnly = $true
$forecastGrid.AutoGenerateColumns = $false
$forecastGrid.AllowUserToAddRows = $false
$forecastGrid.AllowUserToDeleteRows = $false
$forecastGrid.RowHeadersVisible = $false
$forecastGrid.SelectionMode = 'FullRowSelect'
# BorderStyle None - jinak tabulka měla svůj vlastní 3D okraj navíc k rámečku GroupBoxu kolem
# a vypadalo to jako "box v boxu" se zbytečnou mezerou; takhle splyne s okolní plochou.
$forecastGrid.BorderStyle = [System.Windows.Forms.BorderStyle]::None
$forecastGrid.CellBorderStyle = [System.Windows.Forms.DataGridViewCellBorderStyle]::SingleHorizontal
$forecastGrid.ColumnHeadersBorderStyle = [System.Windows.Forms.DataGridViewHeaderBorderStyle]::None
$forecastGrid.BackgroundColor = $script:Palette.GridBack

# SortMode NotSortable - je to statický 3denní přehled v chronologickém pořadí, kliknutím na
# hlavičku by šel řádky přeskládat abecedně podle textu ve sloupci, což pořadí dnů jen rozhodí.
$colFcDate = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$colFcDate.Name = 'Date'
$colFcDate.HeaderText = 'Den'
$colFcDate.Width = 90
$colFcDate.SortMode = [System.Windows.Forms.DataGridViewColumnSortMode]::NotSortable

$colFcCondition = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$colFcCondition.Name = 'Condition'
$colFcCondition.HeaderText = 'Stav'
$colFcCondition.AutoSizeMode = 'Fill'
$colFcCondition.MinimumWidth = 110
$colFcCondition.SortMode = [System.Windows.Forms.DataGridViewColumnSortMode]::NotSortable

$colFcMin = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$colFcMin.Name = 'Min'
$colFcMin.HeaderText = 'Min'
$colFcMin.Width = 70
$colFcMin.SortMode = [System.Windows.Forms.DataGridViewColumnSortMode]::NotSortable

$colFcMax = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$colFcMax.Name = 'Max'
$colFcMax.HeaderText = 'Max'
$colFcMax.Width = 70
$colFcMax.SortMode = [System.Windows.Forms.DataGridViewColumnSortMode]::NotSortable

$colFcRain = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
$colFcRain.Name = 'RainChance'
$colFcRain.HeaderText = 'Srážky'
$colFcRain.Width = 80
$colFcRain.SortMode = [System.Windows.Forms.DataGridViewColumnSortMode]::NotSortable

[void]$forecastGrid.Columns.AddRange([System.Windows.Forms.DataGridViewColumn[]]@(
    $colFcDate, $colFcCondition, $colFcMin, $colFcMax, $colFcRain
))

$forecastGrid.DefaultCellStyle.BackColor = $script:Palette.GridBack
$forecastGrid.DefaultCellStyle.ForeColor = $script:Palette.GridText
$forecastGrid.ColumnHeadersDefaultCellStyle.BackColor = $script:Palette.GridHeaderBack
$forecastGrid.ColumnHeadersDefaultCellStyle.ForeColor = $script:Palette.GridHeaderText
$forecastGrid.GridColor = $script:Palette.GridLine

# Je to jen statický přehled k přečtení, ne interaktivní výběr - zvýrazňování vybrané
# buňky/řádku by tu nemělo žádný smysl, proto se výběr po kliknutí hned zruší.
$forecastGrid.DefaultCellStyle.SelectionBackColor = $script:Palette.GridBack
$forecastGrid.DefaultCellStyle.SelectionForeColor = $script:Palette.GridText
$forecastGrid.Add_SelectionChanged({ $forecastGrid.ClearSelection() })

[void]$weatherLayout.Controls.Add($weatherCurrentPanel, 0, 0)
[void]$weatherLayout.Controls.Add($weatherDetails, 0, 1)
[void]$weatherLayout.Controls.Add($forecastGrid, 0, 2)
[void]$weatherLayout.Controls.Add($quickAppsSection, 0, 3)
[void]$weatherGroup.Controls.Add($weatherLayout)
