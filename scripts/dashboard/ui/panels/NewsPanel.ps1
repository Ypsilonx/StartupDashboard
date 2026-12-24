# Panel zpráv: rozložení, seznam, náhled anotace a filtr zdrojů.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje $config a modul News.

$script:NewsRowTextColor = $script:Palette.GridText

$newsGroup = New-Object System.Windows.Forms.GroupBox
$newsGroup.Text = 'Zpravodajský kanál'
$newsGroup.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$newsGroup.Dock = 'Fill'
$newsGroup.BackColor = [System.Drawing.Color]::Transparent

$newsLayout = New-Object System.Windows.Forms.TableLayoutPanel
$newsLayout.Dock = 'Fill'
$newsLayout.BackColor = [System.Drawing.Color]::Transparent
$newsLayout.RowCount = 3
$newsLayout.ColumnCount = 1
[void]$newsLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
[void]$newsLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 66)))
[void]$newsLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))

$newsList = New-Object System.Windows.Forms.ListView
$newsList.Dock = 'Fill'
$newsList.View = 'Details'
$newsList.FullRowSelect = $true
$newsList.GridLines = $true
$newsList.HideSelection = $false
$newsList.MultiSelect = $false
$newsList.Activation = [System.Windows.Forms.ItemActivation]::Standard
$newsList.HotTracking = $false
$newsList.HoverSelection = $false
$newsList.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$newsList.BackColor = $script:Palette.GridBack
$newsList.ForeColor = $script:Palette.GridText
$newsList.Columns.Add('Zdroj', 130) | Out-Null
$newsList.Columns.Add('Titulek', 400) | Out-Null
$newsList.Columns.Add('Publikováno', 130) | Out-Null

$newsPreviewPanel = New-Object System.Windows.Forms.Panel
$newsPreviewPanel.Dock = 'Fill'
$newsPreviewPanel.BackColor = $script:Palette.SurfaceAlt
$newsPreviewPanel.Padding = New-Object System.Windows.Forms.Padding(8, 6, 8, 6)

$newsPreviewLabel = New-Object System.Windows.Forms.Label
$newsPreviewLabel.Dock = 'Fill'
$newsPreviewLabel.AutoSize = $false
$newsPreviewLabel.BackColor = [System.Drawing.Color]::Transparent
$newsPreviewLabel.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$newsPreviewLabel.ForeColor = $script:Palette.TextSecondary
$newsPreviewLabel.Text = 'Vyber zprávu pro zobrazení anotace.'

[void]$newsPreviewPanel.Controls.Add($newsPreviewLabel)

$script:AllNewsItems = @()
$script:NewsFilterState = [ordered]@{}
$script:HoveredNewsItem = $null
$isUpdatingNewsFilter = $false
$sourceFilterCheckBoxes = New-Object System.Collections.Generic.List[System.Windows.Forms.CheckBox]

$newsFooterLayout = New-Object System.Windows.Forms.TableLayoutPanel
$newsFooterLayout.Dock = 'Fill'
$newsFooterLayout.BackColor = [System.Drawing.Color]::Transparent
$newsFooterLayout.ColumnCount = 1
$newsFooterLayout.RowCount = 2
[void]$newsFooterLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
[void]$newsFooterLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 42)))
$newsFooterLayout.AutoSize = $true
$newsFooterLayout.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink

$newsFilterSection = New-Object System.Windows.Forms.TableLayoutPanel
$newsFilterSection.Dock = 'Top'
$newsFilterSection.BackColor = [System.Drawing.Color]::Transparent
$newsFilterSection.AutoSize = $true
$newsFilterSection.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
$newsFilterSection.ColumnCount = 1
$newsFilterSection.RowCount = 2
[void]$newsFilterSection.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
[void]$newsFilterSection.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))

$filterLabel = New-Object System.Windows.Forms.Label
$filterLabel.Text = 'Filtr zdrojů:'
$filterLabel.AutoSize = $true
$filterLabel.BackColor = [System.Drawing.Color]::Transparent
$filterLabel.ForeColor = $script:Palette.TextSecondary
$filterLabel.Margin = New-Object System.Windows.Forms.Padding(8, 8, 8, 4)

$newsFilterGrid = New-Object System.Windows.Forms.TableLayoutPanel
$newsFilterGrid.Dock = 'Fill'
$newsFilterGrid.BackColor = [System.Drawing.Color]::Transparent
$newsFilterGrid.AutoSize = $true
$newsFilterGrid.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
$newsFilterGrid.ColumnCount = 3
$newsFilterGrid.RowCount = 3
$newsFilterGrid.GrowStyle = [System.Windows.Forms.TableLayoutPanelGrowStyle]::AddRows
[void]$newsFilterGrid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 33.34)))
[void]$newsFilterGrid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 33.33)))
[void]$newsFilterGrid.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 33.33)))
[void]$newsFilterGrid.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
[void]$newsFilterGrid.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
[void]$newsFilterGrid.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))

$allSourcesCheckBox = New-Object System.Windows.Forms.CheckBox
$allSourcesCheckBox.Text = 'ALL'
$allSourcesCheckBox.Checked = $true
$allSourcesCheckBox.AutoSize = $true
$allSourcesCheckBox.BackColor = [System.Drawing.Color]::Transparent
$allSourcesCheckBox.ForeColor = $script:Palette.TextSecondary
$allSourcesCheckBox.Margin = New-Object System.Windows.Forms.Padding(6, 4, 6, 4)
$allSourcesCheckBox.Anchor = 'Left'

$newsButtonPanel = New-Object System.Windows.Forms.Panel
$newsButtonPanel.Dock = 'Fill'
$newsButtonPanel.BackColor = [System.Drawing.Color]::Transparent
$newsButtonPanel.Height = 42

$openNewsButton = New-Object System.Windows.Forms.Button
$openNewsButton.Text = 'Otevřít článek'
$openNewsButton.Location = New-Object System.Drawing.Point(10, 6)
$openNewsButton.Size = New-Object System.Drawing.Size(120, 30)
$openNewsButton.BackColor = $script:Palette.ButtonBack
$openNewsButton.ForeColor = $script:Palette.ButtonText

$refreshNewsButton = New-Object System.Windows.Forms.Button
$refreshNewsButton.Text = 'Obnovit zprávy'
$refreshNewsButton.Location = New-Object System.Drawing.Point(140, 6)
$refreshNewsButton.Size = New-Object System.Drawing.Size(130, 30)
$refreshNewsButton.BackColor = $script:Palette.ButtonBack
$refreshNewsButton.ForeColor = $script:Palette.ButtonText

[void]$newsButtonPanel.Controls.Add($openNewsButton)
[void]$newsButtonPanel.Controls.Add($refreshNewsButton)

<#
.SYNOPSIS
Sestaví filtr podle zapnutých zdrojů v konfiguraci. Zaškrtnuté zdroje, které zůstaly, nechá zaškrtnuté.

.OUTPUTS
System.Void
#>
function Update-NewsSourceFilter {
    $checkedSources = @($sourceFilterCheckBoxes | Where-Object { $_.Checked } | ForEach-Object { $_.Text })
    $newsFilterGrid.SuspendLayout()
    $newsFilterGrid.Controls.Clear()
    foreach ($oldCheckBox in $sourceFilterCheckBoxes) {
        $oldCheckBox.Dispose()
    }
    $sourceFilterCheckBoxes.Clear()

    $sourceNames = @($config.newsFeeds | Where-Object { Test-NewsFeedEnabled -Feed $_ } | ForEach-Object { [string]$_.name } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
    foreach ($sourceName in $sourceNames) {
        $sourceCheckBox = New-Object System.Windows.Forms.CheckBox
        $sourceCheckBox.Text = $sourceName
        $sourceCheckBox.Checked = $sourceName -in $checkedSources
        $sourceCheckBox.AutoSize = $true
        $sourceCheckBox.BackColor = [System.Drawing.Color]::Transparent
        $sourceCheckBox.ForeColor = $script:Palette.TextSecondary
        $sourceCheckBox.Margin = New-Object System.Windows.Forms.Padding(6, 4, 6, 4)
        $sourceCheckBox.Anchor = 'Left'
        # $applyNewsFilter vzniká až v NewsActions.ps1, hledá se při kliknutí.
        $sourceCheckBox.Add_CheckedChanged({ & $applyNewsFilter $false })
        [void]$sourceFilterCheckBoxes.Add($sourceCheckBox)
    }

    $filterCells = @($allSourcesCheckBox) + $sourceFilterCheckBoxes.ToArray()
    for ($index = 0; $index -lt $filterCells.Count; $index++) {
        $row = [int]([Math]::Floor($index / 3))
        $col = [int]($index % 3)
        [void]$newsFilterGrid.Controls.Add($filterCells[$index], $col, $row)
    }
    $newsFilterGrid.ResumeLayout()

    if (@($sourceFilterCheckBoxes | Where-Object { $_.Checked }).Count -eq 0) {
        $allSourcesCheckBox.Checked = $true
    }
}

Update-NewsSourceFilter

[void]$newsFilterSection.Controls.Add($filterLabel, 0, 0)
[void]$newsFilterSection.Controls.Add($newsFilterGrid, 0, 1)

[void]$newsFooterLayout.Controls.Add($newsFilterSection, 0, 0)
[void]$newsFooterLayout.Controls.Add($newsButtonPanel, 0, 1)

[void]$newsLayout.Controls.Add($newsList, 0, 0)
[void]$newsLayout.Controls.Add($newsPreviewPanel, 0, 1)
[void]$newsLayout.Controls.Add($newsFooterLayout, 0, 2)
[void]$newsGroup.Controls.Add($newsLayout)
