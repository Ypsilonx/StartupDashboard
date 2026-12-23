# Skryté aplikace v okně Software: ty, které přes winget aktualizovat nejde nebo se aktualizují samy.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1 a sdílí s ním proměnné.
# Vyžaduje $config, $script:ActiveConfigPath a $script:SoftwareState.

<#
.SYNOPSIS
Vrátí skryté aplikace z konfigurace.

.OUTPUTS
System.Object[] s vlastnostmi id a name.
#>
function Get-HiddenUpdates {
    return @($config['hiddenUpdates'] | Where-Object { $null -ne $_ })
}

<#
.SYNOPSIS
Zjistí, jestli je aplikace skrytá.

.PARAMETER Id
Identifikátor aplikace ve wingetu.

.OUTPUTS
System.Boolean
#>
function Test-UpdateHidden {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id
    )

    return $Id -in @(Get-HiddenUpdates | ForEach-Object id)
}

<#
.SYNOPSIS
Skryje aplikaci ze seznamu, nebo ji vrátí, a volbu uloží. Aplikace samotné se nedotkne.

.PARAMETER Id
Identifikátor aplikace ve wingetu.

.PARAMETER Name
Název pro nabídku skrytých aplikací.

.PARAMETER Hidden
$true skryje, $false vrátí do seznamu.

.OUTPUTS
System.Void
#>
function Set-UpdateHidden {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [bool]$Hidden
    )

    $previous = @(Get-HiddenUpdates)
    $updated = @($previous | Where-Object { $_.id -ne $Id })
    if ($Hidden) {
        $updated += [PSCustomObject]@{ id = $Id; name = $Name }
    }

    $config['hiddenUpdates'] = $updated
    try {
        Save-DashboardConfig -Config $config -ConfigPath $script:ActiveConfigPath
        $status = if ($Hidden) { 'Stav: {0} je skrytá, vrátíš ji tlačítkem Skryté' -f $Name } else { 'Stav: {0} je zpět v seznamu' -f $Name }
    }
    catch {
        $config['hiddenUpdates'] = $previous
        $status = 'Stav: volbu se nepodařilo uložit - {0}' -f $_.Exception.Message
    }

    Update-SoftwareGrid
    Set-SoftwareBusy -Busy $false -Status $status
}

<#
.SYNOPSIS
Otevře pod tlačítkem nabídku skrytých aplikací, kliknutí aplikaci vrátí do seznamu.

.PARAMETER Button
Tlačítko Skryté.

.PARAMETER Menu
Nabídka, která se naplní a otevře.

.OUTPUTS
System.Void
#>
function Show-HiddenUpdatesMenu {
    param(
        [Parameter(Mandatory = $true)]
        [System.Windows.Forms.Button]$Button,

        [Parameter(Mandatory = $true)]
        [System.Windows.Forms.ContextMenuStrip]$Menu
    )

    $Menu.Items.Clear()
    foreach ($update in Get-HiddenUpdates | Sort-Object name) {
        # Zdvojené & se v nabídce zobrazí jako jedno.
        $menuItem = $Menu.Items.Add(('Vrátit do seznamu: {0}' -f $update.name.Replace('&', '&&')))
        $menuItem.Tag = $update
        $menuItem.Add_Click({
            param($sender, $e)
            if ($null -eq $script:SoftwareState.Job) {
                Set-UpdateHidden -Id $sender.Tag.id -Name $sender.Tag.name -Hidden $false
            }
        })
    }
    $Menu.Show($Button, 0, $Button.Height)
}
