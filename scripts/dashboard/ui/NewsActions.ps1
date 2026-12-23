# Chování panelu zpráv: cache, vykreslení, filtr, otevírání článků a obnovení.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje prvky z NewsPanel.ps1, $statusLabel a $newsCachePath.

$openSelectedNewsItem = {
    if ($newsList.SelectedItems.Count -eq 0) {
        return
    }

    $url = [string]$newsList.SelectedItems[0].Tag.Link
    if ([string]::IsNullOrWhiteSpace($url)) {
        return
    }

    Start-Process $url | Out-Null
}

$loadNewsFromCache = {
    if (-not (Test-Path -LiteralPath $newsCachePath)) {
        $script:AllNewsItems = @()
        return $false
    }

    try {
        $raw = Get-Content -LiteralPath $newsCachePath -Raw -Encoding UTF8
        $cached = ConvertFrom-Json -InputObject $raw
        $loadedItems = New-Object System.Collections.Generic.List[object]

        foreach ($entry in @($cached)) {
            if ($null -eq $entry) {
                continue
            }

            $published = $null
            if ($entry.Published) {
                try {
                    $published = Get-Date ([string]$entry.Published)
                }
                catch {
                    $published = $null
                }
            }

            $loadedItems.Add([PSCustomObject]@{
                Source = [string]$entry.Source
                Title = [string]$entry.Title
                Link = [string]$entry.Link
                Published = $published
                Description = [string]$entry.Description
            })
        }

        $script:AllNewsItems = @($loadedItems)
        return ($script:AllNewsItems.Count -gt 0)
    }
    catch {
        $script:AllNewsItems = @()
        return $false
    }
}

$saveNewsToCache = {
    try {
        $toSave = $script:AllNewsItems | ForEach-Object {
            [PSCustomObject]@{
                Source = [string]$_.Source
                Title = [string]$_.Title
                Link = [string]$_.Link
                Published = if ($_.Published) { ([datetime]$_.Published).ToString('o') } else { $null }
                Description = [string]$_.Description
            }
        }

        $json = $toSave | ConvertTo-Json -Depth 3
        Set-Content -LiteralPath $newsCachePath -Value $json -Encoding UTF8
    }
    catch {
        # Zápis cache je best-effort. Při chybě nechceme blokovat dashboard.
    }
}

$renderNewsList = {
    $newsList.BeginUpdate()
    $newsList.Items.Clear()
    $script:HoveredNewsItem = $null
    $newsPreviewLabel.Text = 'Vyber zprávu pro zobrazení anotace.'

    $selectedSources = @($sourceFilterCheckBoxes | Where-Object { $_.Checked } | ForEach-Object { $_.Text })
    $showAllSources = $allSourcesCheckBox.Checked -or $selectedSources.Count -eq 0

    $itemsToRender = if ($showAllSources) {
        $script:AllNewsItems
    }
    else {
        $script:AllNewsItems | Where-Object { $_.Source -in $selectedSources }
    }

    foreach ($item in $itemsToRender) {
        $row = New-Object System.Windows.Forms.ListViewItem([string]$item.Source)
        [void]$row.SubItems.Add([string]$item.Title)
        $timeText = if ($item.Published) { $item.Published.ToString('dd.MM. HH:mm') } else { '-' }
        [void]$row.SubItems.Add($timeText)
        $row.ForeColor = $script:NewsRowTextColor
        $row.Tag = [PSCustomObject]@{ Link = [string]$item.Link; Description = [string]$item.Description }
        [void]$newsList.Items.Add($row)
    }

    $newsList.EndUpdate()

    $sourceWidth = 140
    $timeWidth = 132
    # Rezerva kompenzuje rámeček a vnitřní scrollbar, aby nevznikal horizontální posuvník.
    $titleWidth = $newsList.ClientSize.Width - ($sourceWidth + $timeWidth + 24)
    if ($titleWidth -lt 180) {
        $titleWidth = 180
    }

    $newsList.Columns[0].Width = $sourceWidth
    $newsList.Columns[1].Width = $titleWidth
    $newsList.Columns[2].Width = $timeWidth
}

$refreshNewsFromInternet = {
    $newsLoadError = $null
    try {
        $script:AllNewsItems = @(Get-NewsFeedItems -Feeds $config.newsFeeds -MaxItemsPerFeed 6)
        & $saveNewsToCache
    }
    catch {
        $newsLoadError = $_.Exception.Message
    }

    & $renderNewsList
    return $newsLoadError
}

$applyNewsFilter = {
    param([bool]$changedAll)

    if ($isUpdatingNewsFilter) {
        return
    }

    $isUpdatingNewsFilter = $true
    try {
        if ($changedAll -and $allSourcesCheckBox.Checked) {
            foreach ($cb in $sourceFilterCheckBoxes) {
                $cb.Checked = $false
            }
        }
        else {
            $selectedCount = @($sourceFilterCheckBoxes | Where-Object { $_.Checked }).Count
            if ($selectedCount -gt 0) {
                $allSourcesCheckBox.Checked = $false
            }
            else {
                $allSourcesCheckBox.Checked = $true
            }
        }

        $script:NewsFilterState.Clear()
        $script:NewsFilterState['All'] = [bool]$allSourcesCheckBox.Checked
        $script:NewsFilterState['Selected'] = @($sourceFilterCheckBoxes | Where-Object { $_.Checked } | ForEach-Object { $_.Text })
        & $renderNewsList
        $statusLabel.Text = ('Stav: filtr zpráv aplikován {0}' -f (Get-Date -Format 'HH:mm:ss'))
    }
    finally {
        $isUpdatingNewsFilter = $false
    }
}

$allSourcesCheckBox.Add_CheckedChanged({
    & $applyNewsFilter $true
})

foreach ($sourceCheckBox in $sourceFilterCheckBoxes) {
    $sourceCheckBox.Add_CheckedChanged({
        & $applyNewsFilter $false
    })
}

$newsList.Add_SizeChanged({
    if ($newsList.Columns.Count -ge 3) {
        $sourceWidth = 140
        $timeWidth = 132
        $titleWidth = $newsList.ClientSize.Width - ($sourceWidth + $timeWidth + 24)
        if ($titleWidth -lt 180) {
            $titleWidth = 180
        }

        $newsList.Columns[0].Width = $sourceWidth
        $newsList.Columns[1].Width = $titleWidth
        $newsList.Columns[2].Width = $timeWidth
    }
})

$newsList.Add_MouseMove({
    param($sender, $e)
    $itemUnderCursor = $newsList.GetItemAt($e.X, $e.Y)

    if ($null -ne $script:HoveredNewsItem -and $script:HoveredNewsItem -ne $itemUnderCursor) {
        $script:HoveredNewsItem.ForeColor = $script:NewsRowTextColor
    }

    if ($null -ne $itemUnderCursor) {
        $newsList.Cursor = [System.Windows.Forms.Cursors]::Hand
        $itemUnderCursor.ForeColor = [System.Drawing.Color]::RoyalBlue
        $script:HoveredNewsItem = $itemUnderCursor
    }
    else {
        $newsList.Cursor = [System.Windows.Forms.Cursors]::Default
        $script:HoveredNewsItem = $null
    }
})

$newsList.Add_MouseLeave({
    $newsList.Cursor = [System.Windows.Forms.Cursors]::Default
    if ($null -ne $script:HoveredNewsItem) {
        $script:HoveredNewsItem.ForeColor = $script:NewsRowTextColor
        $script:HoveredNewsItem = $null
    }
})

$newsList.Add_MouseClick({
    param($sender, $e)
    if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) {
        return
    }

    $item = $newsList.GetItemAt($e.X, $e.Y)
    if ($null -eq $item) {
        return
    }

    # Jednoklik jen vybere položku (zobrazí anotaci v náhledu) - otevření odkazu je na dvojkliku.
    $item.Selected = $true
})

$newsList.Add_DoubleClick({
    & $openSelectedNewsItem
})

$openNewsButton.Add_Click({
    if ($newsList.SelectedItems.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Vyber nejdřív článek ze seznamu.', 'Info') | Out-Null
        return
    }

    $url = [string]$newsList.SelectedItems[0].Tag.Link
    if ([string]::IsNullOrWhiteSpace($url)) {
        [System.Windows.Forms.MessageBox]::Show('U této položky není odkaz.', 'Info') | Out-Null
        return
    }

    & $openSelectedNewsItem
})

$newsList.Add_SelectedIndexChanged({
    if ($newsList.SelectedItems.Count -eq 0) {
        $newsPreviewLabel.Text = 'Vyber zprávu pro zobrazení anotace.'
        return
    }

    $description = [string]$newsList.SelectedItems[0].Tag.Description
    $newsPreviewLabel.Text = if ([string]::IsNullOrWhiteSpace($description)) { '(bez anotace)' } else { $description }
})

$refreshNewsAction = {
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $statusLabel.Text = 'Stav: načítám zprávy...'
    try {
        $newsErr = & $refreshNewsFromInternet
        if ($null -eq $newsErr) {
            $statusLabel.Text = ('Stav: zprávy aktualizovány {0}' -f (Get-Date -Format 'HH:mm:ss'))
        }
        else {
            $statusLabel.Text = ('Stav: chyba zpráv - {0}' -f $newsErr)
        }
    }
    finally {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
}

$refreshNewsButton.Add_Click($refreshNewsAction)
