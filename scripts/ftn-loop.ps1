<#
 ftn-loop.ps1 - every 15 minutes: sync the board -> binkd calls the hubs -> sync again

   Run it on the machine that runs binkd (Tardis), in the folder that holds ftn-sync.ps1 and binkd-poll.ps1:
     .\ftn-loop.ps1                    every 15 minutes until Ctrl+C
     .\ftn-loop.ps1 -EveryMinutes 30
     .\ftn-loop.ps1 -Once              one round, then stop (a test)

 The round itself is binkd-poll.ps1: ftn-sync.ps1 (the board's packets into binkd's outbound), then binkd once per hub, one after the other
 (FidoNet, then ROF, whose one session covers all four of its networks), then ftn-sync.ps1 again (what arrived goes to the board's FTN/IN).
 Stop the old hourly loop first.
#>
param(
    [string]$Binkd     = "D:\binkd",
    [int]$EveryMinutes = 15,
    [string[]]$Hubs    = @("1:387/0", "64:500/0"),
    [switch]$Once
)
$poll = Join-Path $PSScriptRoot "binkd-poll.ps1"
if (-not (Test-Path $poll)) { throw "binkd-poll.ps1 must be in the same folder as this script ($PSScriptRoot)" }
if ($Once) { & $poll -Binkd $Binkd -EveryMinutes $EveryMinutes -Hubs $Hubs -Once }
else       { & $poll -Binkd $Binkd -EveryMinutes $EveryMinutes -Hubs $Hubs }
