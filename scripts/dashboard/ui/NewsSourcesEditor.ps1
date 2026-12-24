# Editor zdrojů zpráv v okně Nastavení: zapnutí, přidání a odebrání RSS/Atom kanálu.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje BackgroundJob.ps1, modul News a $script:Palette.

# Ovládací prvky otevřeného editoru (plní New-NewsSourcesEditor).
$script:NewsSourcesEditor = $null
# Otevřené okno pro přidání zdroje. Výsledek ověření, který doběhne až po jeho zavření, se podle Id zahodí.
$script:NewsSourceCheck = $null

<#
.SYNOPSIS
Přidá zdroj do seznamu v editoru.

.PARAMETER Name
Název zdroje.

.PARAMETER Url
Adresa RSS nebo Atom.

.PARAMETER Enabled
Jestli se má zdroj stahovat.

.OUTPUTS
System.Void
#>
function Add-NewsSourceRow {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [bool]$Enabled
    )

    $row = New-Object System.Windows.Forms.ListViewItem($Name)
    $row.Tag = $Url
    $row.ToolTipText = $Url
    $row.Checked = $Enabled
    [void]$script:NewsSourcesEditor.List.Items.Add($row)
}

<#
.SYNOPSIS
Vytvoří editor zdrojů zpráv. Změny zůstávají jen v něm, dokud si je volající nepřečte.

.PARAMETER Feeds
Zdroje z konfigurace.

.OUTPUTS
System.Windows.Forms.Panel
#>
function New-NewsSourcesEditor {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Feeds
    )

    $panel = New-Object System.Windows.Forms.Panel
    $panel.Size = New-Object System.Drawing.Size(380, 172)

    $label = New-Object System.Windows.Forms.Label
    $label.Text = 'Zdroje zpráv (stahují se jen zaškrtnuté)'
    $label.Location = New-Object System.Drawing.Point(0, 0)
    $label.Size = New-Object System.Drawing.Size(380, 24)

    $list = New-Object System.Windows.Forms.ListView
    $list.View = 'Details'
    $list.HeaderStyle = 'None'
    $list.CheckBoxes = $true
    $list.FullRowSelect = $true
    $list.HideSelection = $false
    $list.MultiSelect = $false
    $list.ShowItemToolTips = $true
    $list.Location = New-Object System.Drawing.Point(0, 28)
    $list.Size = New-Object System.Drawing.Size(265, 140)
    # Rezerva na svislý posuvník, aby nevznikl i vodorovný.
    [void]$list.Columns.Add('Název', 238)

    $addButton = New-Object System.Windows.Forms.Button
    $addButton.Text = 'Přidat…'
    $addButton.Location = New-Object System.Drawing.Point(275, 28)
    $addButton.Size = New-Object System.Drawing.Size(105, 32)

    $removeButton = New-Object System.Windows.Forms.Button
    $removeButton.Text = 'Odebrat'
    $removeButton.Location = New-Object System.Drawing.Point(275, 66)
    $removeButton.Size = New-Object System.Drawing.Size(105, 32)
    $removeButton.Enabled = $false

    $script:NewsSourcesEditor = @{ Label = $label; List = $list; AddButton = $addButton; RemoveButton = $removeButton }
    foreach ($feed in $Feeds) {
        Add-NewsSourceRow -Name ([string]$feed.name) -Url ([string]$feed.url) -Enabled (Test-NewsFeedEnabled -Feed $feed)
    }

    $list.Add_SelectedIndexChanged({
        $script:NewsSourcesEditor.RemoveButton.Enabled = $script:NewsSourcesEditor.List.SelectedItems.Count -gt 0
    })
    $addButton.Add_Click({ Show-AddNewsSourceWindow -Owner $script:NewsSourcesEditor.List.FindForm() })
    $removeButton.Add_Click({
        foreach ($row in @($script:NewsSourcesEditor.List.SelectedItems)) {
            $row.Remove()
        }
    })

    $panel.Controls.AddRange([System.Windows.Forms.Control[]]@($label, $list, $addButton, $removeButton))
    return $panel
}

<#
.SYNOPSIS
Obarví editor podle aktuálního motivu.

.OUTPUTS
System.Void
#>
function Update-NewsSourcesEditorColors {
    $editor = $script:NewsSourcesEditor
    $editor.Label.ForeColor = $script:Palette.TextPrimary
    $editor.List.BackColor = $script:Palette.GridBack
    $editor.List.ForeColor = $script:Palette.GridText
    foreach ($button in $editor.AddButton, $editor.RemoveButton) {
        $button.BackColor = $script:Palette.ButtonBack
        $button.ForeColor = $script:Palette.ButtonText
    }
}

<#
.SYNOPSIS
Přečte zdroje z editoru ve tvaru pro konfiguraci.

.OUTPUTS
Objekty name, url a enabled.
#>
function Get-EditedNewsFeeds {
    foreach ($row in $script:NewsSourcesEditor.List.Items) {
        [PSCustomObject]@{ name = $row.Text; url = [string]$row.Tag; enabled = $row.Checked }
    }
}

<#
.SYNOPSIS
Otevře okno pro přidání zdroje. Zdroj se přidá, až když adresa vrátí platný RSS nebo Atom.

.PARAMETER Owner
Okno, nad kterým se dialog otevře.

.OUTPUTS
System.Void
#>
function Show-AddNewsSourceWindow {
    param(
        [Parameter(Mandatory = $true)]
        [System.Windows.Forms.Form]$Owner
    )

    $window = New-Object System.Windows.Forms.Form
    $window.Text = 'Přidat zdroj zpráv'
    $window.StartPosition = 'CenterParent'
    $window.FormBorderStyle = 'FixedDialog'
    $window.MaximizeBox = $false
    $window.MinimizeBox = $false
    $window.ShowInTaskbar = $false
    $window.ClientSize = New-Object System.Drawing.Size(460, 206)
    $window.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $window.BackColor = $script:Palette.FormBack
    $window.ForeColor = $script:Palette.TextPrimary

    $nameLabel = New-Object System.Windows.Forms.Label
    $nameLabel.Text = 'Název'
    $nameLabel.Location = New-Object System.Drawing.Point(20, 21)
    $nameLabel.Size = New-Object System.Drawing.Size(100, 24)

    $nameBox = New-Object System.Windows.Forms.TextBox
    $nameBox.Location = New-Object System.Drawing.Point(125, 18)
    $nameBox.Size = New-Object System.Drawing.Size(315, 26)

    $urlLabel = New-Object System.Windows.Forms.Label
    $urlLabel.Text = 'Adresa RSS'
    $urlLabel.Location = New-Object System.Drawing.Point(20, 57)
    $urlLabel.Size = New-Object System.Drawing.Size(100, 24)

    $urlBox = New-Object System.Windows.Forms.TextBox
    $urlBox.Location = New-Object System.Drawing.Point(125, 54)
    $urlBox.Size = New-Object System.Drawing.Size(315, 26)

    foreach ($box in $nameBox, $urlBox) {
        $box.BackColor = $script:Palette.GridBack
        $box.ForeColor = $script:Palette.GridText
    }

    $messageLabel = New-Object System.Windows.Forms.Label
    $messageLabel.Location = New-Object System.Drawing.Point(20, 90)
    $messageLabel.Size = New-Object System.Drawing.Size(420, 56)
    $messageLabel.AutoEllipsis = $true

    $confirmButton = New-Object System.Windows.Forms.Button
    $confirmButton.Text = 'Ověřit a přidat'
    $confirmButton.Location = New-Object System.Drawing.Point(180, 154)
    $confirmButton.Size = New-Object System.Drawing.Size(145, 34)

    $cancelAddButton = New-Object System.Windows.Forms.Button
    $cancelAddButton.Text = 'Zrušit'
    $cancelAddButton.Location = New-Object System.Drawing.Point(335, 154)
    $cancelAddButton.Size = New-Object System.Drawing.Size(105, 34)
    $cancelAddButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    foreach ($button in $confirmButton, $cancelAddButton) {
        $button.BackColor = $script:Palette.ButtonBack
        $button.ForeColor = $script:Palette.ButtonText
    }

    $script:NewsSourceCheck = @{
        Id = [guid]::NewGuid()
        Window = $window
        NameBox = $nameBox
        UrlBox = $urlBox
        MessageLabel = $messageLabel
        ConfirmButton = $confirmButton
    }
    $confirmButton.Add_Click({ Start-NewsSourceCheck })

    $window.Controls.AddRange([System.Windows.Forms.Control[]]@($nameLabel, $nameBox, $urlLabel, $urlBox, $messageLabel, $confirmButton, $cancelAddButton))
    $window.AcceptButton = $confirmButton
    $window.CancelButton = $cancelAddButton
    try {
        if ($window.ShowDialog($Owner) -eq [System.Windows.Forms.DialogResult]::OK) {
            Add-NewsSourceRow -Name $nameBox.Text.Trim() -Url $urlBox.Text.Trim() -Enabled $true
        }
    }
    finally {
        $script:NewsSourceCheck = $null
        $window.Dispose()
    }
}

<#
.SYNOPSIS
Zkontroluje vyplněné údaje a na pozadí ověří, že adresa vrací RSS nebo Atom.

.OUTPUTS
System.Void
#>
function Start-NewsSourceCheck {
    $check = $script:NewsSourceCheck
    $name = $check.NameBox.Text.Trim()
    $url = $check.UrlBox.Text.Trim()
    $rows = @($script:NewsSourcesEditor.List.Items)

    $problem = if ($name -eq '') { 'Vyplň název zdroje.' }
    elseif ($url -notmatch '^https?://[^\s/]+') { 'Adresa musí začínat http:// nebo https://.' }
    elseif (@($rows | Where-Object { $_.Text -eq $name }).Count -gt 0) { 'Zdroj s tímto názvem už v seznamu je.' }
    elseif (@($rows | Where-Object { $_.Tag -eq $url }).Count -gt 0) { 'Tato adresa už v seznamu je.' }
    else { '' }
    if ($problem -ne '') {
        $check.MessageLabel.Text = $problem
        return
    }

    $check.MessageLabel.Text = 'Ověřuji adresu…'
    foreach ($control in $check.NameBox, $check.UrlBox, $check.ConfirmButton) {
        $control.Enabled = $false
    }
    Start-BackgroundJob -ArgumentList $check.Id, $name, $url -ScriptBlock {
        param($moduleDirectory, $id, $name, $url)
        $message = ''
        try {
            $ErrorActionPreference = 'Stop'
            Import-Module (Join-Path $moduleDirectory 'News.psm1')
            $result = Get-NewsFeedItems -Feeds @([PSCustomObject]@{ name = $name; url = $url }) -MaxItemsPerFeed 1
            if ($result.Errors.Count -gt 0) {
                $message = $result.Errors[0].Message
            }
        }
        catch {
            $message = $_.Exception.Message
        }
        [PSCustomObject]@{ Id = $id; Message = $message }
    } -OnComplete {
        param($output, $errorText)
        if ($output.Count -gt 0) {
            Complete-NewsSourceCheck -Id $output[-1].Id -Message $output[-1].Message
        }
    }
}

<#
.SYNOPSIS
Zpracuje výsledek ověření: platný zdroj okno potvrdí, jinak se ukáže důvod.

.PARAMETER Id
Označení okna, pro které ověření běželo.

.PARAMETER Message
Text chyby, prázdný při úspěchu.

.OUTPUTS
System.Void
#>
function Complete-NewsSourceCheck {
    param(
        [Parameter(Mandatory = $true)]
        [guid]$Id,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Message
    )

    $check = $script:NewsSourceCheck
    if ($null -eq $check -or $check.Id -ne $Id) {
        return
    }

    if ($Message -eq '') {
        $check.Window.DialogResult = [System.Windows.Forms.DialogResult]::OK
        return
    }
    $check.MessageLabel.Text = 'Zdroj nejde načíst: {0}' -f $Message
    foreach ($control in $check.NameBox, $check.UrlBox, $check.ConfirmButton) {
        $control.Enabled = $true
    }
}
