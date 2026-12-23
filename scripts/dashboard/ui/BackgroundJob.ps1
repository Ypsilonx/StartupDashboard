# Jednorázová práce na pozadí pro panely: spustí úlohu a výsledek předá zpět v UI vlákně.
# Načítá se přes dot-sourcing ze StartupDashboard.ps1.

$script:BackgroundJobs = New-Object System.Collections.Generic.List[object]

# Jak často se kontroluje, jestli úlohy doběhly (ms).
$script:BackgroundJobTimer = New-Object System.Windows.Forms.Timer
$script:BackgroundJobTimer.Interval = 100
$script:BackgroundJobTimer.Add_Tick({ Update-BackgroundJobs })

<#
.SYNOPSIS
Spustí úlohu na pozadí.

.PARAMETER ScriptBlock
Kód úlohy. První parametr je vždy složka s moduly, protože úloha moduly hlavního vlákna nevidí.

.PARAMETER ArgumentList
Další argumenty úlohy.

.PARAMETER OnComplete
Blok volaný v UI vlákně s parametry $output (pole výsledků) a $errorText (prázdný při úspěchu).

.OUTPUTS
System.Void
#>
function Start-BackgroundJob {
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,

        [Parameter()]
        [object[]]$ArgumentList = @(),

        [Parameter(Mandatory = $true)]
        [scriptblock]$OnComplete
    )

    $moduleDirectory = Join-Path -Path $PSScriptRoot -ChildPath '..\modules'
    $script:BackgroundJobs.Add(@{
        Job = Start-ThreadJob -ScriptBlock $ScriptBlock -ArgumentList (@($moduleDirectory) + $ArgumentList)
        OnComplete = $OnComplete
    })
    $script:BackgroundJobTimer.Start()
}

<#
.SYNOPSIS
Obsluha časovače: předá výsledky doběhlých úloh.

.OUTPUTS
System.Void
#>
function Update-BackgroundJobs {
    foreach ($entry in $script:BackgroundJobs.ToArray()) {
        if ($entry.Job.State -notin 'Completed', 'Failed', 'Stopped') {
            continue
        }

        [void]$script:BackgroundJobs.Remove($entry)
        $output = @()
        $errorText = ''
        try {
            $output = @(Receive-Job -Job $entry.Job -ErrorAction Stop)
        }
        catch {
            $errorText = $_.Exception.Message
        }
        Remove-Job -Job $entry.Job -Force
        & $entry.OnComplete $output $errorText
    }

    if ($script:BackgroundJobs.Count -eq 0) {
        $script:BackgroundJobTimer.Stop()
    }
}
