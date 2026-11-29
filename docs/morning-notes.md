# Morning notes

Done overnight (all on the C64U, build 372 deployed, console exempt):
- BBS.CFG, user table and screens use the UCI DOS target (names `BBS.CFG.SEQ`, `SYSDATA/USERS.SEQ`, `SYSTEXT/<module>`).
- Lockout: 5 wrong passwords lock the account for 10 minutes. Console logon exempt.
- Idle timeout: warn 5 min, log off 6 min; setup items 5 and 6 (0 = off). Console exempt.
- Dated log in `LOG/YYYYMMDD.TXT`.
- Idle values reset to 5 and 6 after testing.

Not verified: remote telnet callers (needs the relay), PAL, date rollover. Simulators are stale (see backlog).
Left alone: Tester account, old files listed in the backlog housekeeping. Nothing committed to git.
