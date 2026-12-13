# FidoNet node application (draft, 2026-12-12)

Nothing here has been sent. Fill the [BRACKETS], read Policy 4 (https://www.fidonet.org/policy4.txt) and ask the coordinator what sender address an applicant should use.

## Where it goes

| | |
|---|---|
| To | the net coordinator of net 387: `1:387/0` (South_Central_Texas_Net; "Interim NC" in the 2026-12-13 nodelist; the Region 19 coordinator `1:19/0` is the same person) |
| Reach | binkp `sursum-corda.com` port 24554 (flag IBN), email contact in the nodelist entry (INA / IMI) |
| Must be | a netmail message, not a local message on the coordinator's system (https://www.fidonet.org/joinfido.html) |
| Takes | up to two weeks |

## The message (type it after `NM`)

Address: `1:387/0`   To name: `Sysop` (or the coordinator's name as the nodelist spells it)   Subject: `Node number request, net 387`

```
Hello,

I would like to apply for a FidoNet node number in net 387, South_Central_Texas_Net (Austin, Texas).

Name:           [YOUR NAME]
System name:    [BBS NAME]
Location:       Austin, TX
Sysop handle:   [HANDLE, optional]
Phone:          -Unpublished-   (internet only)
Max speed:      [e.g. 300 / "no dial-up"]
Software:       Ultimate64 BBS on a Commodore 64 Ultimate (own software), binkd for the mailer
Mailer:         binkd, binkp over TCP/IP, port 24554, reachable at [HOSTNAME OR "outbound only"]
Flags:          CM,IBN,INA:[HOSTNAME]   (or: CM,IBN if outbound only)
Contact:        [EMAIL]
Hours:          binkd runs 24 hours a day (ZMH is covered)
Uplink/hub:     [your hub in net 387, or "please assign"]

I have read Policy 4 and will follow it. I understand this request has to reach you as netmail,
and that you may not be able to answer until the address is listed.
My mailer address for this request is [SENDER ADDRESS]. Please tell me if you want it different.

Thank you,
[YOUR NAME]
```

Fields change over the years: if the coordinator wants other lines, follow them.

## binkd lines (D:\binkd\binkd.cfg)

```
domain fidonet D:\binkd\outbound 1        # zone 1 is the folder without a suffix (the script's -Domain fidonet -DomainZone 1)

address [SENDER ADDRESS]@fidonet           # see the open question below
sysname "[BBS NAME]"
location "Austin, TX"
sysop "[YOUR NAME]"

# the net coordinator (no session password for a first, unsecured call: "-")
node 1:387/0@fidonet sursum-corda.com,24554 - c
```

After the application is accepted: change `address` to the assigned `1:387/NNN@fidonet`, put the hub's address, host and the password they give you in a second `node` line, and enter the address, `ADR=` and the network name `FIDONET` in the F3 Networks page (zone 1).

Sync script for this network: `.\ftn-sync.ps1 -Uplink 387/0 ...` is not enough: its `-Uplink` is `zone:net/node`, so `-Uplink 1:387/0 -Domain fidonet -DomainZone 1`.

## Open question: the sender address

binkd needs an `address`, and the coordinator needs somewhere to reply. A not-yet-listed applicant has no address. Policy 4 and the coordinator say what to use; ask by email first. Do not invent a node number in net 387: an address you make up may belong to a real system.
