# The relay and your network

## Why a relay

The C64 Ultimate's network interface can only dial **out**: nothing on the Internet can connect to it. The
board therefore dials out to a small program, the **telnet relay**, and waits. Callers connect to the relay, and
the relay passes their bytes to the board and back.

```
caller (SyncTERM)  ->  your router  ->  PC running the relay  <-  C64 Ultimate (dials out)
```

The relay is a Windows service. Run it on a PC that is on whenever you want the board to be reachable.
Callers use telnet or SSH. One link carries all four nodes of the Ultimate, so up to four callers can be online
at once, on one board or spread over several (see *Running several boards*).

## Where to run the relay

Where to run the relay is the sysop's decision; the board only needs to reach the relay's BBS port (6400). Most
sysops install it on a Windows PC on their home network and open ports on their router for incoming telnet, SSH or
both. That is the setup this chapter describes.

The link between the Ultimate and the relay is plain, unencrypted TCP with no password, so keep it private:

- **On your own network (the usual choice):** the BBS link never leaves your LAN, and only the caller ports (23, and
  2222 for SSH) are exposed to the Internet.
- **Somewhere else (a cloud server, a friend's PC):** only if the link between the Ultimate and the relay is private, for
  example both are on the same Tailscale network (the Ultimate itself cannot run Tailscale, so give it a route through a
  Tailscale subnet router on your LAN). Without a private link, anyone who can see that traffic or reach port 6400 can
  read or take over a caller's session.

## Install the relay on the PC

1. Download `Ultimate64BBSRelay-<version>.msi` from the relay's GitHub releases page and run it. It installs the `Ultimate64BBSRelay`
   Windows service, which starts now and at every boot.
2. Open the Windows firewall for the three ports. In an elevated PowerShell:

   ```powershell
   New-NetFirewallRule -DisplayName "Telnet Relay (callers)" -Direction Inbound -Protocol TCP -LocalPort 23 -Action Allow
   New-NetFirewallRule -DisplayName "Telnet Relay (SSH callers)" -Direction Inbound -Protocol TCP -LocalPort 2222 -Action Allow
   New-NetFirewallRule -DisplayName "Telnet Relay (BBS)" -Direction Inbound -Protocol TCP -LocalPort 6400 -Action Allow -RemoteAddress <the Ultimate's IP>
   ```

   The BBS port (6400) has no password: anyone who reaches it receives the next caller's connection. Limit it to the
   Ultimate's address as shown, and do **not** forward it on your router.
3. Give the PC a fixed address on your network (a DHCP reservation in the router is easiest). The board is told this
   address, so it must not change.

## Tell the board where the relay is

On the Ultimate press F3 (setup), open **IP-Relay** in the HOST part and set the relay's host name or address and the
registration port 6400 (the relay's `BbsPort`), and set **Enabled** to `Y` (the default is `N`: a board with the relay off answers only the console). Use Test to check the link. The Ultimate's own address is in its network settings menu; the relay needs it in step 2 of the installation above. See *Configuration*. Save: the board connects, and the relay reports it in the Windows Event Log
(source `Ultimate64BBSRelay`).

## Let callers in from the Internet

Callers connect to your router's public address, so the router must forward the caller ports to the PC.

1. In the router's settings find **Port forwarding** (also called virtual server or NAT).
2. Forward **TCP 23** to the PC's address, port 23 (telnet).
3. Optional, for SSH: forward **TCP 2222** to the PC, port 2222.
4. Never forward 6400.
5. Find your public address (for example by searching "what is my IP"). It usually changes now and then. A free
   dynamic-DNS name (DuckDNS, No-IP and similar) gives callers a stable name such as `mybbs.duckdns.org`; most
   routers can update it for you.
6. Test from outside your network, for example a phone on mobile data with a telnet app or SyncTERM:
   `mybbs.duckdns.org` port 23.

Notes for newcomers:

- Some Internet providers block port 23 or put you behind carrier-grade NAT (the router's WAN address is not the
  address "what is my IP" shows, or starts with 100.64). Port forwarding cannot work behind carrier-grade NAT: ask
  the provider for a public address, or run the relay elsewhere over a private link (see *Where to run the relay*).
- If you want callers to use a different public port (for example 2323 for telnet), forward 2323 to the PC's 23.

## Settings of the relay

The relay's settings are in `appsettings.json` in its install folder (`C:\Program Files\ISWIX LLC\Relay`). The
defaults suit the board. After a change: `Restart-Service Ultimate64BBSRelay`. The settings you are most likely to change:

| Setting | Default | What for |
| --- | --- | --- |
| `CallerPort` | 23 | the telnet port callers use |
| `SshPort` | 2222 | the SSH port; 0 turns SSH off |
| `BbsPort` | 6400 | the port the board dials |
| `Messages.Busy`, `Messages.Offline` | text | what a caller sees when the board is full or not connected (lower case: the relay does not know the caller's terminal yet) |
| `Messages.PressAnyKey`, `Messages.PressAnyKeySeconds` | `press any key to exit...`, 60 | after the Busy or Offline text the relay waits for a key (or this many seconds) before it drops the line, so a terminal such as SyncTERM does not close its window before the text is read. Empty text: no wait |
| `BoardListenerGraceSeconds` | 1800 | after the board's link ends, the boards' ports stay open this long, so a caller gets the Offline text and not a refused connection |
| `MenuTimeoutSeconds` | 60 | how long a caller may sit at the board menu |
| `TelnetDetectMilliseconds` | 300 | leave on; it tells the board whether a caller is telnet or raw |

Installing a newer relay replaces `appsettings.json` with the default, so copy yours somewhere safe first. The
relay's own README lists every setting.

## SSH callers

With SSH on, callers connect with an SSH client (`ssh -p 2222 mybbs.duckdns.org`). There is no SSH password:
the relay accepts any SSH client, and the board's own logon (handle and password) is the only gate, as with telnet.
SSH encrypts the connection. The relay makes its host keys on the first start (in `C:\ProgramData\Ultimate64BBSRelay`);
keep them, or every caller's SSH client will warn that the server changed.

## Several boards: the board menu

When the Ultimate runs more than one board, each board registers itself with the relay (its name, and its own ports if it has
any), and a caller who connects to the relay's menu port sees a list in lower case:

```
select a board:

  1  the golden temple
  2  stock ultimate64

number:
```

He types the number and is connected to that board. With one board registered there is no menu. A board that has its own
ports (set in the board's IP-Relay screen) is reached directly on those ports. If several Ultimates are connected to one
relay, the menu lists every board of every Ultimate (the Ultimate's host name is added in brackets). See *Running several
boards*.

## What callers see when something is wrong

| Situation | Caller sees |
| --- | --- |
| All nodes in use | the `Busy` message, then `press any key to exit...`, then disconnected |
| Board not connected to the relay (switched off, rebooting) | `all systems are currently offline. please try again in a while.`, then `press any key to exit...` |
| Several boards are registered | the board menu (below) |

## Troubleshooting the link

| Symptom | Check |
| --- | --- |
| Callers get "offline" | Is the Ultimate on and the board running? Is **Relay host** the PC's current address? Is the BBS port allowed in the firewall (from the Ultimate's address)? Is the `Ultimate64BBSRelay` service running? |
| Works at home, not from outside | The router forward (port, PC address), the PC's firewall rule, the provider blocking port 23, carrier-grade NAT |
| Works until the router reboots | The PC lost its fixed address, or the dynamic-DNS name is stale |
| SSH client warns the server changed | The relay's host keys were lost or replaced; callers must accept the new key |

## When the link drops

If the relay or the network drops during a call, the board logs that caller off quickly and cleanly, and the node
is available again at once for the next caller. The board then automatically tries to re-establish the connection with the relay, so nothing needs restarting. If the relay is down, the board keeps trying until it is back.
