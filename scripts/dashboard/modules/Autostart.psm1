Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:ShortcutName = 'Startup dashboard.lnk'
$script:EntryScript = [System.IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '..\..\StartupInfo.ps1'))

<#
.SYNOPSIS
Zjistí, jestli se tento dashboard spouští po přihlášení do Windows.

.PARAMETER Directory
Složka se zástupcem, výchozí je Po spuštění aktuálního uživatele.

.OUTPUTS
System.Boolean - $false i pro zástupce, který vede na jinou (např. přesunutou) kopii dashboardu.
#>
function Test-DashboardAutostart {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$Directory = [Environment]::GetFolderPath('Startup')
    )

    $shortcutPath = Join-Path -Path $Directory -ChildPath $script:ShortcutName
    if (-not (Test-Path -LiteralPath $shortcutPath)) {
        return $false
    }

    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcutPath)
    return $shortcut.Arguments.Contains($script:EntryScript, [StringComparison]::OrdinalIgnoreCase)
}

<#
.SYNOPSIS
Zapne nebo vypne spouštění dashboardu po přihlášení do Windows.

.PARAMETER Enabled
$true vytvoří zástupce, $false ho smaže.

.PARAMETER Directory
Složka se zástupcem, výchozí je Po spuštění aktuálního uživatele.

.OUTPUTS
System.Void
#>
function Set-DashboardAutostart {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [bool]$Enabled,

        [Parameter()]
        [string]$Directory = [Environment]::GetFolderPath('Startup')
    )

    $shortcutPath = Join-Path -Path $Directory -ChildPath $script:ShortcutName
    if (-not $Enabled) {
        if (Test-Path -LiteralPath $shortcutPath) {
            Remove-Item -LiteralPath $shortcutPath
        }
        return
    }

    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcutPath)
    # conhost --headless nevytvoří okno konzole; "pwsh -WindowStyle Hidden" by při startu bliklo.
    $shortcut.TargetPath = Join-Path -Path $env:windir -ChildPath 'System32\conhost.exe'
    $shortcut.Arguments = '--headless "{0}" -NoProfile -ExecutionPolicy Bypass -File "{1}"' -f (Get-Command pwsh).Source, $script:EntryScript
    $shortcut.WorkingDirectory = Split-Path -Path $script:EntryScript -Parent
    $shortcut.Description = 'Startup dashboard'
    $shortcut.Save()
}

Export-ModuleMember -Function Test-DashboardAutostart, Set-DashboardAutostart
