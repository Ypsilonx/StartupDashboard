# Aktualizace aplikací: otevře terminál s wingetem, všechno ostatní řeší uživatel v něm.

# Příkaz předepsaný na řádku terminálu. Spustí se až Enterem.
$script:UpdatesCommand = 'winget upgrade --all'

<#
.SYNOPSIS
Otevře terminál, vypíše dostupné aktualizace a předepíše příkaz k jejich instalaci.

.OUTPUTS
System.Void
#>
function Open-UpdatesTerminal {
    # Text jde vložit až do běžícího příkazového řádku, proto se čeká na první nečinnost terminálu.
    $startup = @'
winget upgrade
$null = Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -Action {
    [Microsoft.PowerShell.PSConsoleReadLine]::Insert('__COMMAND__')
}
'@.Replace('__COMMAND__', $script:UpdatesCommand)
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($startup))
    Start-Process -FilePath 'pwsh.exe' -ArgumentList '-NoLogo', '-NoExit', '-EncodedCommand', $encoded -WorkingDirectory $env:USERPROFILE
}
