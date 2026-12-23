# Postup před aktualizací jedné aplikace: čerstvá kontrola → dotaz → případné zavření → aktualizace.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.

# Jak dlouho čekat, než se aplikace po slušném požádání zavře (sekundy).
$script:SoftwareCloseTimeout = 10

<#
.SYNOPSIS
Znovu zkontroluje aplikaci těsně před aktualizací, protože seznam může být starý.

.PARAMETER Item
Položka seznamu ze SoftwareState.Items.

.OUTPUTS
System.Void
#>
function Start-SoftwareCheckJob {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Item
    )

    $script:SoftwareState.Upgrade = $Item
    Set-SoftwareRowResult -Id $Item.Id -Text 'Kontroluji…'
    Start-SoftwareJob -Kind 'Check' -Status ('Stav: kontroluji {0}...' -f $Item.Name) -ArgumentList $Item -ScriptBlock {
        param($moduleDirectory, $item)
        $ErrorActionPreference = 'Stop'
        Import-Module (Join-Path $moduleDirectory 'WingetChecks.psm1')
        Get-UpgradeCheck -Updates @($item)
    }
}

<#
.SYNOPSIS
Požádá na pozadí aplikaci o zavření, nebo ji násilně ukončí.

.PARAMETER Force
Násilné ukončení. Volej jen po potvrzení uživatelem.

.OUTPUTS
System.Void
#>
function Start-SoftwareCloseJob {
    param(
        [Parameter()]
        [switch]$Force
    )

    $item = $script:SoftwareState.Upgrade
    Set-SoftwareRowResult -Id $item.Id -Text 'Zavírám aplikaci…'
    Start-SoftwareJob -Kind 'Close' -Status ('Stav: zavírám {0}...' -f $item.Name) -ArgumentList $item, $script:SoftwareCloseTimeout, ([bool]$Force) -ScriptBlock {
        param($moduleDirectory, $item, $timeout, $force)
        $ErrorActionPreference = 'Stop'
        Import-Module (Join-Path $moduleDirectory 'WingetChecks.psm1')
        Stop-UpgradeBlocker -Processes $item.Check.Processes -TimeoutSeconds $timeout -Force:$force
        [PSCustomObject]@{
            Forced = $force
            # Nová kontrola pozná i procesy, které se mezitím spustily znovu.
            Check = Get-UpgradeCheck -Updates @($item)
        }
    }
}

<#
.SYNOPSIS
Ukončí postup bez aktualizace a vrátí okno do klidu.

.PARAMETER Status
Text stavového řádku.

.OUTPUTS
System.Void
#>
function Stop-SoftwareUpgradeFlow {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Status
    )

    $script:SoftwareState.Upgrade = $null
    Update-SoftwareGrid
    Set-SoftwareBusy -Busy $false -Status $Status
}

<#
.SYNOPSIS
Podle čerstvé kontroly se zeptá uživatele, jak pokračovat.

.PARAMETER Output
Výsledek Get-UpgradeCheck, nebo $null při chybě kontroly.

.PARAMETER ErrorText
Text chyby úlohy.

.OUTPUTS
System.Void
#>
function Complete-SoftwareCheck {
    param(
        [Parameter()]
        [object]$Output,

        [Parameter()]
        [string]$ErrorText
    )

    $item = $script:SoftwareState.Upgrade
    if ($null -eq $script:SoftwareState.Window) {
        # Okno se mezitím zavřelo, není koho se zeptat.
        $script:SoftwareState.Upgrade = $null
        return
    }

    if ($null -ne $Output) {
        $item.Check = $Output
    }
    $versions = '{0} → {1}' -f $item.CurrentVersion, $item.AvailableVersion

    if ($null -ne $Output -and $Output.State -eq 'Running') {
        $processText = ($Output.Processes | Group-Object -Property Name | ForEach-Object { '{0} ({1}×)' -f $_.Name, $_.Count }) -join ', '
        if ($Output.CanClose) {
            $message = "{0} právě běží, aktualizace by mohla selhat.`n`nProcesy: {1}`nVerze: {2}`n`nPřed zavřením si ulož práci. Po aktualizaci aplikaci spusť znovu sám." -f $item.Name, $processText, $versions
            $choices = @(
                @{ Text = 'Zavřít a aktualizovat'; Value = 'Close' }
                @{ Text = 'Přesto zkusit'; Value = 'Upgrade' }
                @{ Text = 'Přeskočit'; Value = 'Skip' }
            )
        }
        else {
            $message = "{0} se právě používá, aktualizace může selhat nebo přerušit běžící práci.`n`nProcesy: {1}`nVerze: {2}`n`nDashboard je sám nezavře: jde o nástroj na příkazové řádce, službu nebo program správce. Ukonči je tam, kde běží." -f $item.Name, $processText, $versions
            $choices = @(
                @{ Text = 'Přesto zkusit'; Value = 'Upgrade' }
                @{ Text = 'Přeskočit'; Value = 'Skip' }
            )
        }
    }
    else {
        $note = if ($null -eq $Output) { 'Kontrola selhala: {0}' -f $ErrorText } elseif ($Output.State -ne 'Ok') { 'Pozor: {0}.' -f $Output.Text } else { '' }
        $message = ("Aktualizovat {0}?`n`nVerze: {1}`n`n{2}" -f $item.Name, $versions, $note).Trim()
        $choices = @(
            @{ Text = 'Aktualizovat'; Value = 'Upgrade' }
            @{ Text = 'Zrušit'; Value = 'Skip' }
        )
    }

    switch (Show-SoftwareChoice -Message $message -Choices $choices) {
        'Close' { Start-SoftwareCloseJob }
        'Upgrade' { Start-SoftwareUpgradeJob -Item $item }
        default { Stop-SoftwareUpgradeFlow -Status ('Stav: {0} přeskočeno' -f $item.Name) }
    }
}

<#
.SYNOPSIS
Po pokusu o zavření spustí aktualizaci, nebo nabídne násilné ukončení.

.PARAMETER Output
Objekt s vlastnostmi Forced a Check, nebo $null při chybě.

.PARAMETER ErrorText
Text chyby úlohy.

.OUTPUTS
System.Void
#>
function Complete-SoftwareClose {
    param(
        [Parameter()]
        [object]$Output,

        [Parameter()]
        [string]$ErrorText
    )

    $item = $script:SoftwareState.Upgrade
    if ($null -eq $Output) {
        Save-SoftwareResult -Kind 'Error' -Text ('Aplikaci se nepodařilo zavřít: {0}' -f $ErrorText)
        return
    }
    $item.Check = $Output.Check
    if ($Output.Check.State -ne 'Running') {
        Start-SoftwareUpgradeJob -Item $item
        return
    }
    if ($Output.Forced -or $null -eq $script:SoftwareState.Window) {
        Save-SoftwareResult -Kind 'Error' -Text 'Aplikaci se nepodařilo zavřít. Ukonči ji ručně a zkus to znovu.'
        return
    }

    $message = "{0} stále běží. Možná čeká na uložení práce, nebo je schovaná v liště u hodin.`n`nZkus ji ukončit sám a pak klikni na Zkusit znovu. Při násilném ukončení se neuložená práce ztratí." -f $item.Name
    $choices = @(
        @{ Text = 'Zkusit znovu'; Value = 'Retry' }
        # Co zbylo, může být už jen služba nebo nástroj, a ty se nezavírají.
        if ($Output.Check.CanClose) { @{ Text = 'Ukončit násilně'; Value = 'Force' } }
        @{ Text = 'Zrušit'; Value = 'Skip' }
    )
    switch (Show-SoftwareChoice -Message $message -Choices $choices) {
        'Retry' { Start-SoftwareCheckJob -Item $item }
        'Force' { Start-SoftwareCloseJob -Force }
        default { Stop-SoftwareUpgradeFlow -Status ('Stav: {0} přeskočeno' -f $item.Name) }
    }
}

<#
.SYNOPSIS
Zobrazí dotaz s vlastními tlačítky v barvách motivu.

.PARAMETER Message
Text dotazu.

.PARAMETER Choices
Tlačítka zleva doprava jako hashtable Text a Value. Poslední je bezpečná volba (Esc, křížek i Enter).

.OUTPUTS
System.String - Value zvoleného tlačítka.
#>
function Show-SoftwareChoice {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter(Mandatory = $true)]
        [hashtable[]]$Choices
    )

    $palette = $script:SoftwareState.Window.Palette
    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Aktualizace aplikace'
    $dialog.StartPosition = 'CenterParent'
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.ShowInTaskbar = $false
    $dialog.BackColor = $palette.FormBack
    $dialog.Font = New-Object System.Drawing.Font('Segoe UI', 10)

    $messageLabel = New-Object System.Windows.Forms.Label
    $messageLabel.Text = $Message
    $messageLabel.ForeColor = $palette.TextPrimary
    $messageLabel.Location = New-Object System.Drawing.Point(20, 18)
    $messageLabel.MaximumSize = New-Object System.Drawing.Size(500, 0)
    $messageLabel.AutoSize = $true
    [void]$dialog.Controls.Add($messageLabel)

    $buttonTop = 18 + $messageLabel.GetPreferredSize((New-Object System.Drawing.Size(500, 0))).Height + 20
    $right = 520
    for ($i = $Choices.Count - 1; $i -ge 0; $i--) {
        $choiceButton = New-Object System.Windows.Forms.Button
        $choiceButton.Text = $Choices[$i].Text
        $choiceButton.Size = New-Object System.Drawing.Size(160, 34)
        $choiceButton.Location = New-Object System.Drawing.Point(($right - 160), $buttonTop)
        $choiceButton.BackColor = $palette.ButtonBack
        $choiceButton.ForeColor = $palette.ButtonText
        $choiceButton.Tag = $Choices[$i].Value
        $choiceButton.Add_Click({
            param($sender, $e)
            $parentForm = $sender.FindForm()
            $parentForm.Tag = $sender.Tag
            $parentForm.Close()
        })
        [void]$dialog.Controls.Add($choiceButton)
        if ($i -eq $Choices.Count - 1) {
            $dialog.CancelButton = $choiceButton
            $dialog.AcceptButton = $choiceButton
            $dialog.ActiveControl = $choiceButton
        }
        $right -= 170
    }
    $dialog.ClientSize = New-Object System.Drawing.Size(540, ($buttonTop + 52))
    $dialog.Tag = $Choices[-1].Value

    [void]$dialog.ShowDialog($script:SoftwareState.Window.Form)
    $result = [string]$dialog.Tag
    $dialog.Dispose()
    return $result
}
