# FidoNet node application (draft, 2026-12-12)

Nothing here has been sent. Fill the [BRACKETS] and read Policy 4 (https://www.fidonet.org/policy4.txt), section 2.2: it lists what the request must contain and which from-address an applicant uses.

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

I would like to apply for a FidoNet node number in net 387, South_Central_Texas_Net (Cedar Park, Texas).

Name:           [YOUR NAME]
System name:    [BBS NAME]
Location:       Cedar Park, TX
Sysop handle:   [HANDLE, optional]
Voice phone:    [YOUR VOICE NUMBER]   (Policy 4 asks for it; kept confidential by the coordinator)
System phone:   none, internet only (binkp over TCP/IP)
Hours:          netmail and BBS: 24 hours a day
Max speed:      no modem, TCP/IP only
Software:       Ultimate64 BBS on a Commodore 64 Ultimate (own software); mailer binkd (binkp, port 24554), no modem
Reachable at:   [HOSTNAME OR "outbound only"]
Flags:          CM,IBN,INA:[HOSTNAME]   (or: CM,IBN if outbound only)
Contact:        [EMAIL]
Uplink/hub:     [your hub in net 387, or "please assign"]

I have read Policy 4 and agree to abide by it and all the current policies of FidoNet.
This request is sent from 1:387/9999, the applicant address Policy 4 names; please tell me if net 387
wants a different one, or how you will reach me before my address is listed.

Thank you,
[YOUR NAME]
```

Fields change over the years: if the coordinator wants other lines, follow them.

## binkd lines (D:\binkd\binkd.cfg)

```
domain fidonet D:\binkd\outbound 1        # zone 1 is the folder without a suffix (the script's -Domain fidonet -DomainZone 1)

address 1:387/9999@fidonet                 # the applicant address of Policy 4, section 2.2 (net/9999)
sysname "[BBS NAME]"
location "Cedar Park, TX"
sysop "[YOUR NAME]"

# the net coordinator (no session password for a first, unsecured call: "-")
node 1:387/0@fidonet sursum-corda.com,24554 - c
```

After the application is accepted: change `address` to the assigned `1:387/NNN@fidonet`, put the hub's address, host and the password they give you in a second `node` line, and enter the address, `ADR=` and the network name `FIDONET` in the F3 Networks page (zone 1).

Sync script for this network: `.\ftn-sync.ps1 -Uplink 387/0 ...` is not enough: its `-Uplink` is `zone:net/node`, so `-Uplink 1:387/0 -Domain fidonet -DomainZone 1`.

## The sender address (settled by Policy 4)

Policy 4 section 2.2: an applicant uses `-1/-1` if the software can, otherwise `net/9999`: for net 387 that is `1:387/9999`. Never the address of an existing system. A node number is a 16-bit field in a packet: `99999` (seen in some advice) cannot be used. Put `1:387/9999` in the F3 Networks page (zone 1, network FIDONET) while the request is open, then the assigned address.

Because 1:387/9999 is not in the nodelist, the coordinator cannot call back to it: the reply comes by email, or when the net's system finds your binkd. Say in the message how to reach you.
