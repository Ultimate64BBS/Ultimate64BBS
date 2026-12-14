<#
 ftn-sync.ps1 - moves FidoNet packets between binkd and the board (the board's drive is reached by FTP, curl.exe does the work)

   inbound : <Binkd>\inbound\*.pkt          -> <Board>/FTN/IN/        (the board's FTNIN command or the nightly run reads them)
   outbound: <Board>/FTN/OUT/*.PKT          -> <Binkd>\outbound\<domain>\<net><node>.out   (a normal-flavour netmail packet for the uplink)

 The outbound packet is addressed to the uplink (the packet header's destination is rewritten, the INTL line keeps the real destination), so binkd
 delivers it and the hub routes it. Arcmail bundles (.mo1, .tu0 ... ZIP files) in the inbound folder are opened: their packets go to FTN/IN and the bundle is deleted (only the inbound folder; the packets are tossed by the board's FTNIN).

 Usage (on the machine that runs binkd):
   .\ftn-sync.ps1                               the five networks of the Golden Temple (see the default of -Networks)
   .\ftn-sync.ps1 -Networks 'fidonet,1,1:387/0','commodorenet,64,64:500/0,D:\binkd\password.txt'
   .\ftn-sync.ps1 -Networks ... -Every 60        repeat every 60 seconds (Ctrl+C stops it)
   (the networks of one board: the list is the same as the domain and node lines of binkd.cfg; the packet's destination zone picks the uplink)
#>
param(
    [string]$BoardHost = "192.168.1.64",
    [string]$Board     = "/SD/U64BBS/GOLDEN",       # the board's folder on the Ultimate (the FTN folder is inside it)
    [string]$Binkd     = "D:\binkd",
    # the networks: "domain,default zone,uplink[,packet password file]": as in binkd.cfg (domain <name> <outbound folder> <default zone>) and the uplink's
    # address; the optional file holds the packet password of that uplink (it goes into the header of its outbound packets; leave it out for none).
    # A packet goes to the network whose uplink has the zone of the packet's destination.
    [string[]]$Networks,
    # Legacy, one network: -Uplink 21:1/1 -Domain fsxnet -DomainZone 21
    [string]$Domain    = "fsxnet",
    [int]$DomainZone   = 21,
    [string]$Uplink,
    [int]$Every        = 0
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (-not $Networks -and $Uplink) { $Networks = @("$Domain,$DomainZone,$Uplink") }
if (-not $Networks) {      # no list given: the Golden Temple's five networks (domain, default zone, uplink); give -Networks to use others
    $Networks = @("fidonet,1,1:387/0", "commodorenet,64,64:500/0", "disciplenet,12,12:316/0", "pinet,314,314:413/0", "retronet,80,80:774/0")
}
$nets = @()
foreach ($t in $Networks) {
    $f = $t -split ','
    if ($f.Count -lt 3 -or $f.Count -gt 4 -or $f[2] -notmatch '^(\d+):(\d+)/(\d+)$') { throw "A network looks like fidonet,1,1:387/0 (got $t)" }
    $pw = $null
    if ($f.Count -eq 4 -and $f[3]) { $pw = ([System.IO.File]::ReadAllText($f[3])).Trim(); if ($pw.Length -gt 8) { $pw = $pw.Substring(0, 8) } }
    $nets += [pscustomobject]@{ Domain = $f[0]; DefZone = [int]$f[1]; Zone = [int]$Matches[1]; Net = [int]$Matches[2]; Node = [int]$Matches[3]; Pw = $pw }
}
$base = "ftp://$BoardHost$Board/FTN"

function Log($m) { Write-Host ("{0}  {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $m) }
function Ftp-List($dir) {      # the names in a folder of the board (none when the folder is not there)
    $o = & curl.exe -s --max-time 30 --list-only "$base/$dir/" 2>$null
    if ($LASTEXITCODE -ne 0) { return @() }
    @($o | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notin @('.', '..') })
}

$script:have = @()
function Put-Packet($path, $orig) {       # one packet file to FTN/IN of the board (a free name), checked there; true when it is on the board
    $script:have = Ftp-List "IN"
    $name = $orig.ToUpper()
    if ($script:have -contains $name) { $name = ("{0:X8}.PKT" -f (Get-Random -Maximum ([int]::MaxValue))) }
    & curl.exe -s --max-time 120 --ftp-create-dirs -T $path "$base/IN/$name"
    if ($LASTEXITCODE -ne 0) { Log "inbound $orig`: upload failed, kept"; return $false }
    if ((Ftp-List "IN" | Where-Object { $_ -eq $name }).Count -lt 1) { Log "inbound $orig`: not seen on the board after the upload, kept"; return $false }
    Log "inbound $orig -> FTN/IN/$name ($((Get-Item $path).Length) bytes)"
    return $true
}

function Pass {
    # ---- inbound: binkd -> board
    $inb = Join-Path $Binkd "inbound"
    $have = Ftp-List "IN"
    foreach ($f in Get-ChildItem $inb -Filter *.pkt -File -ErrorAction SilentlyContinue) {
        if ((Get-Date) - $f.LastWriteTime -lt [TimeSpan]::FromSeconds(5)) { continue }     # still being written
        if (Put-Packet $f.FullName $f.Name) { Remove-Item $f.FullName }
    }
    # arcmail bundles (name.mo0 .tu1 ... : ZIP files): the packets inside go to the board, then the bundle is deleted
    foreach ($f in Get-ChildItem $inb -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.(mo|tu|we|th|fr|sa|su)[0-9a-z]$' }) {
        if ((Get-Date) - $f.LastWriteTime -lt [TimeSpan]::FromSeconds(5)) { continue }
        $fs = [System.IO.File]::OpenRead($f.FullName); $sig = New-Object byte[] 4; [void]$fs.Read($sig, 0, 4); $fs.Close()
        if ($sig[0] -ne 0x50 -or $sig[1] -ne 0x4B) { Log "inbound $($f.Name): not a ZIP bundle, left alone"; continue }
        $tmpd = Join-Path $env:TEMP ("ftn-arc-" + [guid]::NewGuid().ToString("N"))
        New-Item -ItemType Directory $tmpd | Out-Null
        $allok = $true; $n = 0
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($f.FullName)
            foreach ($e in $zip.Entries) {
                if ($e.Name -notlike '*.pkt') { Log "inbound $($f.Name): $($e.Name) is not a packet, skipped"; continue }
                $dst = Join-Path $tmpd $e.Name
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dst, $true)
                if (Put-Packet $dst $e.Name) { $n++ } else { $allok = $false }
            }
            $zip.Dispose()
        } catch { Log "inbound $($f.Name): $($_.Exception.Message), kept"; $allok = $false }
        Remove-Item $tmpd -Recurse -Force -ErrorAction SilentlyContinue
        if ($allok) { Remove-Item $f.FullName; Log "inbound $($f.Name): bundle opened, $n packet(s) to the board, bundle deleted" }
    }

    # ---- outbound: board -> binkd
    foreach ($n in Ftp-List "OUT" | Where-Object { $_ -like '*.PKT' }) {
        $tmp = Join-Path $env:TEMP ("ftn-" + $n)
        & curl.exe -s --max-time 120 -o $tmp "$base/OUT/$n"
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $tmp)) { Log "outbound $n`: download failed, kept"; continue }
        $b = [System.IO.File]::ReadAllBytes($tmp); Remove-Item $tmp
        if ($b.Length -lt 60 -or $b[18] -ne 2 -or $b[19] -ne 0) { Log "outbound $n`: not a type 2 packet, kept"; continue }
        # the network: the zone the packet is for (type 2+: offset 48, else 36)
        $dz = $b[48] + 256 * $b[49]; if ($dz -eq 0) { $dz = $b[36] + 256 * $b[37] }
        $u = @($nets | Where-Object { $_.Zone -eq $dz })[0]
        if (-not $u -and $nets.Count -eq 1) { $u = $nets[0] }
        if (-not $u) { Log "outbound $n`: no network for zone $dz, kept"; continue }
        $dir = if ($u.Zone -eq $u.DefZone) { $u.Domain } else { "{0}.{1:x3}" -f $u.Domain, $u.Zone }
        $out = Join-Path (Join-Path $Binkd "outbound") $dir
        New-Item -ItemType Directory -Force $out | Out-Null
        # the packet goes to the uplink: destination node, net, zone, point (and the old zone/net fields) in the header
        foreach ($q in @(@(2, $u.Node), @(22, $u.Net), @(36, $u.Zone), @(48, $u.Zone), @(52, 0))) { $b[$q[0]] = $q[1] -band 255; $b[$q[0] + 1] = ($q[1] -shr 8) -band 255 }
        if ($u.Pw) { for ($k = 0; $k -lt 8; $k++) { $b[26 + $k] = if ($k -lt $u.Pw.Length) { [byte][char]$u.Pw[$k] } else { 0 } } }
        $fn = "{0:x4}{1:x4}" -f $u.Net, $u.Node
        $busy = Join-Path $out "$fn.bsy"
        if (Test-Path $busy) { Log "outbound $n`: the uplink is busy, tried again next pass"; continue }
        $target = Join-Path $out "$fn.out"
        if (Test-Path $target) { Log "outbound $n`: $fn.out is waiting for binkd, tried again next pass"; continue }
        $part = "$target.part"
        [System.IO.File]::WriteAllBytes($part, $b)
        Move-Item $part $target
        & curl.exe -s --max-time 30 -Q "-DELE $Board/FTN/OUT/$n" "ftp://$BoardHost/" -o NUL
        Log "outbound $n -> $target ($($b.Length) bytes, to $($u.Zone):$($u.Net)/$($u.Node) at $($u.Domain))"
    }
}

do {
    try { Pass } catch { Log "error: $($_.Exception.Message)" }
    if ($Every -gt 0) { Start-Sleep -Seconds $Every }
} while ($Every -gt 0)
