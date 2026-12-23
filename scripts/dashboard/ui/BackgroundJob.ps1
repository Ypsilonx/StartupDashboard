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

.PARAMETER OnOutput
Volitelný blok volaný v UI vlákně průběžně pro každý výsledek; ten se pak už nepředává do OnComplete.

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

        [Parameter()]
        [scriptblock]$OnOutput,

        [Parameter(Mandatory = $true)]
        [scriptblock]$OnComplete
    )

    $moduleDirectory = Join-Path -Path $PSScriptRoot -ChildPath '..\modules'
    $script:BackgroundJobs.Add(@{
        Job = Start-ThreadJob -ScriptBlock $ScriptBlock -ArgumentList (@($moduleDirectory) + $ArgumentList)
        OnOutput = $OnOutput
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
        # Stav se čte před výsledky, aby se neztratil výstup vzniklý mezi oběma kroky.
        $isFinished = $entry.Job.State -in 'Completed', 'Failed', 'Stopped'
        if ($null -ne $entry.OnOutput) {
            foreach ($item in @(Receive-Job -Job $entry.Job -ErrorAction SilentlyContinue)) {
                & $entry.OnOutput $item
            }
        }
        if (-not $isFinished) {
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

<#
.SYNOPSIS
Při zavření dashboardu přestane sledovat úlohy a požádá je o ukončení, jinak by skrytý proces čekal.

.OUTPUTS
System.Void
#>
function Stop-BackgroundJobs {
    $script:BackgroundJobTimer.Stop()
    foreach ($entry in $script:BackgroundJobs.ToArray()) {
        $entry.Job.StopJobAsync()
    }
}
