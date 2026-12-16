#!/bin/sh
# Ultimate64 BBS build. Needs 64tass (https://tass64.sourceforge.net/).
#   ./build.sh                      builds build/socktest.prg
#   PROG=muxdemo ./build.sh         builds build/muxdemo.prg (DEMO_NODES=2 by default)
#   PROG=board ./build.sh           builds build/U64BBS.prg (DEMO_NODES nodes, 4 by default)
#   VERSION=2 ./build.sh            builds build/<prog>-2.prg instead
#   PROMPT=1 ./build.sh             socktest only: ask for host[:port] at run time
#   TASS=/path/to/64tass.exe ./build.sh   use a specific assembler
# Looks for $TASS, then tools/64tass(.exe) in this repo, then 64tass or
# 64tass.exe on the PATH.
set -e
cd "$(dirname "$0")"
PROG=${PROG:-socktest}
OUT=$PROG
[ "$PROG" = board ] && OUT=U64BBS     # the board program is called U64BBS.prg
[ "$PROG" = install ] && OUT=INSTALL  # the installer on the disk image
NAME=$OUT${VERSION:+-$VERSION}
PROMPT=${PROMPT:-0}
DEMO_NODES=${DEMO_NODES:-4}

if [ -n "$TASS" ]; then
    :
elif [ -x tools/64tass ]; then
    TASS=tools/64tass
elif [ -x tools/64tass.exe ]; then
    TASS=tools/64tass.exe
elif command -v 64tass >/dev/null 2>&1; then
    TASS=64tass
elif command -v 64tass.exe >/dev/null 2>&1; then
    TASS=64tass.exe
else
    echo "64tass not found." >&2
    echo "Download it from https://tass64.sourceforge.net/ and either put it on your PATH," >&2
    echo "copy 64tass.exe into the tools folder of this repo, or set TASS to its path." >&2
    exit 1
fi

# version text in the title and the banner: BBSVER, or the git tag (0.1.2) and the commits since it (0.1.2+45)
if [ -z "$BBSVER" ]; then
  BBSVER=$(git describe --tags --always 2>/dev/null | sed -E 's/^v//; s/-([0-9]+)-g[0-9a-f]+$/+\1/')
  [ -z "$BBSVER" ] && BBSVER=dev
fi
mkdir -p build
# build number shown in the program banner: counts up on every build
BUILD=$(( $(cat build/buildnum 2>/dev/null || echo 0) + 1 ))
[ -n "$BUILD_NUMBER" ] && BUILD=$BUILD_NUMBER   # CI passes its run number
echo $BUILD > build/buildnum
"$TASS" -D PROMPT_HOST=$PROMPT -D BUILD=$BUILD -D BBSVER=\"${BBSVER}\" -D DEMO_NODES=$DEMO_NODES -D BOARD_NODES=$DEMO_NODES -D TESTCON=${TESTCON:-0} -D BOOTSECS=${BOOTSECS:-0} $TASS_FLAGS -C -B -Wall -o "build/$NAME.prg" -L "build/$NAME.lst" -l "build/$NAME.lab" src/$PROG.asm
echo "built build/$NAME.prg (build $BUILD)"
if [ "$PROG" = board ]; then      # the overlays, made against this core build
    for ov in setup sha users init reg talk ed mail ed2 ed3 ep cc maint menu boards bedit vised visedp areaed areaed2 msgs2 arealst msgs msgs3 msgs4 msgs5 help zsend zrecv adopt grid areaed3 areadel boardrt sysui xfer status nets ftnin ftnw nmail bbsl bbsm vote votev news logon ccr ccp ccq ccx lastc; do
        python3 scripts/ovl.py $ov "build/$NAME.lab" "build/$NAME.$ov.ovl" "$BUILD"
    done
    "$TASS" -b -Wall -o build/u64bbs_kernal.bin src/boot.asm >/dev/null && echo "built build/u64bbs_kernal.bin (the boot Kernal ROM, src/boot.asm)"
fi

python3 scripts/chkmsg.py || exit 1   # every named message must be a section of its module file
