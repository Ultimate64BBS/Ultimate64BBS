<#
 binkd-poll.ps1 - polls the uplinks once an hour, one after the other, and keeps the board and binkd in step

   Each round:  ftn-sync (the board's packets -> binkd's outbound)  ->  binkd polls the hubs one at a time  ->  ftn-sync (what arrived -> the board)

 Why not "binkd -p -P a -P b -P c": that starts every call at the same moment. ROF's hub (call.rofbbs.com) takes one session at a time and
 closes the others, and one session already carries all four of its networks (it announces every address), so ROF is polled ONCE.

 Usage (on the machine that runs binkd, in the repo's scripts folder or with -Sync pointing at ftn-sync.ps1):
   .\binkd-poll.ps1                      every hour, until Ctrl+C
   .\binkd-poll.ps1 -Once                one round, then stop
   .\binkd-poll.ps1 -EveryMinutes 30
   .\binkd-poll.ps1 -Hubs '1:387/0','64:500/0'      the nodes to call, in this order (one per host: do not list two nodes of the same host)
 Stop the old loop first (the cmd window with "for /l %i in (0,0,1) do binkd ...").
#>
param(
    [string]$Binkd        = "D:\binkd",
    [string]$Exe          = "binkd-mingw.exe",
    [string]$Config       = "binkd.cfg",
    # the nodes to call, one per host: FidoNet's hub, then ROF's (the ROF session covers CommodoreNet, DiscipleNet, PiNet and RetroNet)
    [string[]]$Hubs       = @("1:387/0", "64:500/0"),
    [int]$EveryMinutes    = 60,
    [int]$GapSeconds      = 5,
    # ftn-sync.ps1 runs before and after the calls (it moves the packets between the board and binkd); "" = no sync
    [string]$Sync         = (Join-Path $PSScriptRoot "ftn-sync.ps1"),
    [string[]]$Networks   = @("fidonet,1,1:387/0", "commodorenet,64,64:500/0", "disciplenet,12,12:316/0", "pinet,314,314:413/0", "retronet,80,80:774/0"),
    [switch]$Once
)
$ErrorActionPreference = "Stop"
function Log($m) { Write-Host ("{0}  {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $m) }
function Do-Sync {
    if ($Sync -and (Test-Path $Sync)) {
        try { & $Sync -Binkd $Binkd -Networks $Networks } catch { Log "sync failed: $($_.Exception.Message)" }
    } elseif ($Sync) { Log "no ftn-sync.ps1 at $Sync (sync skipped)" }
}
$exe = Join-Path $Binkd $Exe
if (-not (Test-Path $exe)) { throw "binkd not found: $exe" }
Set-Location $Binkd                        # binkd.cfg uses relative names for some files

while ($true) {
    $start = Get-Date
    Log "round starts"
    Do-Sync                                 # the packets the board wrote since the last round
    foreach ($h in $Hubs) {
        Log "polling $h"
        & $exe -p -P $h $Config
        Log "binkd exit code $LASTEXITCODE"
        Start-Sleep -Seconds $GapSeconds    # the hub closes the connection before the next call starts
    }
    Do-Sync                                 # what the calls brought in
    if ($Once) { break }
    $next = $start.AddMinutes($EveryMinutes)
    $wait = [int][Math]::Max(1, ($next - (Get-Date)).TotalSeconds)
    Log "next round at $($next.ToString('HH:mm:ss')) ($wait s)"
    Start-Sleep -Seconds $wait
}
