#!/usr/bin/env python3
"""Make the BBS list data from the Telnet BBS Guide text (planning, docs/bbslist-plan.md).
usage: python3 scripts/bbslist_import.py <full_Dec_26.txt> [out.lst]
Keeps the Commodore and Amiga boards (the Software: field). One record per line, fields separated by |:
 name|host:port|location|software|computer (C64, C128, C64U or Amiga)|nodes|ssh|web|phone|login|note
(phone is a column but is left empty: the guide's dial-up numbers are not imported)"""
import re, sys, html
C64 = {'image bbs','color 64','c-base','cbase','centipede bbs','centipede 128 bbs','commodore','ebbs 128','supra 128 bbs',
       'petscii bbs','vic-bbs','ironbark bbs','ultimateboard','cgbbs','blue board'}
CNET = {'c-net','cnet','cnet pro','cnet ds2','c-net, trapdoor'}
AMI = {'amiexpress','daydream','zeus','abbs','nikom','hermes','excelsior bbs','amiga cbm','reframe','hbbs'}
def asc(s):
    s = html.unescape(s.replace('&nbsp;', ' '))
    s = s.encode('ascii', 'ignore').decode()
    return re.sub(r'[|\s]+', ' ', s).strip()
LOC_FIX = {'UK, UK, UK': 'UK', 'Helsinki, Finland, StrangePlanet': 'Helsinki, Finland', 'Stockholm, SE, Sweden': 'Stockholm, Sweden',
           'Fria Bad, Helsingborg, Skaune, Sweden': 'Helsingborg, Sweden', 'near Frankfurt, Hesse, Germany': 'Frankfurt, Germany',
           'Oakdale, California, USA': 'Oakdale, CA, USA', 'Taasinge, passed Tannhuser Gate, Denmark': 'Taasinge, Denmark'}
C128_HOSTS = {'call.rofbbs.com:8502',         # Reign of Fire III (owner, 2026-12-14)
              '98.169.12.67:6301',            # C128BBS.DDNS.NET (software for the C128)
              'tfcbbs.com:6400',              # Fone Company (Supra 128)
              'particlesbbs.dyndns.org:6400', # Particles! BBS (Centipede 128)
              'bbs.ramifications.ca:5128',    # Ramifications (EBBS 128)
              'twb.wrgnbr.com:6896',          # Time Warp BBS (Centipede 128)
              'tlcbbs.dynu.net:6400',         # Lost Caverns BBS (owner)
              'www.madworldbbs.com:52146'}    # MadWorld BBS (owner)
C64U_HOSTS = {'bbs.iswix.com:6502'}      # The Golden Temple, the C64 Ultimate Board (owner, 2026-12-14)
SW_NAME = {                                  # the names of the software, one spelling each (owner, 2026-12-14); the key is the name in the guide, lower case
    'ultimateboard': 'Ultimate64BBS',          # the software is called Ultimate64BBS
    'cbase': 'C-Base', 'cnet': 'C-Net', 'cnet pro': 'C-Net', 'cnet ds2': 'C-Net DS2', 'c-net, trapdoor': 'C-Net',
    'centipede bbs': 'Centipede', 'centipede 128 bbs': 'Centipede',   # the 128 is the computer, not the software
    'image bbs': 'Image', 'petscii bbs': 'Petscii', 'ebbs 128': 'EBBS', 'supra 128 bbs': 'Supra',
    'excelsior bbs': 'Excelsior', 'ironbark bbs': 'Ironbark',
    'commodore': '', 'amiga cbm': '',          # not software names: left empty
}
EXCLUDE = {'bbs.pharos.rocks'}            # Poignant Beacon (Pharos BBS): HBBS runs on Linux, not on an Amiga (owner, 2026-12-14)
NAME_FIX = {'bbs.iswix.com:6502': 'THE GOLDEN TEMPLE'}   # plain name (owner, 2026-12-14); the computer column says C64U
def host_of(r):
    t = re.search(r'Telnet:[ \t]*(\S+)', r)
    return t.group(1) if t else ''
def clean_name(n):
    return re.sub(r'^[*\s]+', '', n)           # the guide marks some entries with a leading "* "
def clean_loc(l):
    l = re.sub(r'(,\s*)+', ', ', l).strip(' ,')    # "Hedemora, , Sweden" -> "Hedemora, Sweden"
    l = re.sub(r', US$', ', USA', l)
    return LOC_FIX.get(l, l)
def fld(r, k):
    m = re.search(re.escape(k) + r':[ \t]*([^\n]*)', r)
    return m.group(1).strip() if m else ''
def main():
    t = open(sys.argv[1], encoding='latin-1').read()
    out = []
    for r in re.split(r'\n-{60,}\n', t):
        if 'Telnet:' not in r or 'Software:' not in r: continue
        sline = fld(r, 'Software')
        sw = re.split(r'\s*Total Nodes', sline)[0].strip()
        key = sw.lower()
        plat = 'C64' if key in C64 else 'C-Net' if key in CNET else 'Amiga' if key in AMI else None
        if not plat: continue
        if host_of(r) in EXCLUDE: continue
        if plat == 'C-Net' and host_of(r).rsplit(':', 1)[-1] in ('6400', '6501', '8502'):
            plat = 'C64'                        # the owner's rule (2026-12-14): C-Net on port 6400, 6501 or 8502 is the C64 version
        if plat == 'C-Net' and sw.lower() == 'cnet ds2':
            plat = 'C64'                        # C-Net DS2 is a version of C-Net for the C64 (owner, 2026-12-14)
        if plat == 'C-Net':
            plat = 'Amiga'                      # every other C-Net board is the Amiga version (owner, 2026-12-14); the platform is the computer, C-Net is software
        if host_of(r) in C128_HOSTS:
            plat = 'C128'
        if host_of(r) in C64U_HOSTS:
            plat = 'C64U'
        lines = [l for l in r.strip('\n').split('\n') if l.strip()]
        name = clean_name(asc(lines[0]))
        tel = fld(r, 'Telnet').split()
        host = tel[0] if tel else ''
        name = NAME_FIX.get(host if ':' in host else host + ':23', name)
        if host and ':' not in host: host += ':23'
        nodes = (re.search(r'Total Nodes:[ \t]*(\d*)', sline) or [None, ''])[1]
        login = re.sub(r'Total Nodes.*', '', fld(r, 'Login'))
        body = r.split('Login:', 1)[1].split('\n', 1)[1] if 'Login:' in r else ''
        body = re.sub(r'\[/?caption[^\]]*\]|<[^>]+>', ' ', body)     # markup left over from the guide's web page
        note = asc(body)                                         # the whole description (the longest is about 1,900 characters)
        if not SW_NAME.get(key, asc(sw)): continue          # no software name: not listed (owner, 2026-12-14)
        out.append('|'.join([name, host, clean_loc(asc(fld(r, 'Location'))), SW_NAME.get(key, asc(sw)), plat, nodes,
                             asc(fld(r, 'SSH')), asc(fld(r, 'WEB')), '', asc(login), note]))
    out.sort(key=str.upper)
    open(sys.argv[2] if len(sys.argv) > 2 else 'system/bbslist/BBSLIST.LST', 'w', newline='\r\n').write('\n'.join(out) + '\n')
    print(len(out), 'records')
main()
