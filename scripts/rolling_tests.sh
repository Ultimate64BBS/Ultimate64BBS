#!/bin/sh
# Rolling test run: copies the working tree to a private snapshot and runs the whole suite there, so you can keep
# editing, building (build.sh) and deploying while it runs. Results: <snapshot>/results/summary.log and one log per test.
# Usage: sh scripts/rolling_tests.sh [snapshot-dir]    (the default is $TMPDIR/u64bbs-suite-<timestamp>)
cd "$(dirname "$0")/.." || exit 1
SNAP=${1:-${TMPDIR:-/tmp}/u64bbs-suite-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$SNAP/results" || exit 1
for d in src tests scripts system tools docs sdk examples; do [ -e "$d" ] && cp -r "$d" "$SNAP/"; done
cp build.sh "$SNAP/"; mkdir -p "$SNAP/build"
cd "$SNAP" || exit 1
for t in profsim twoboard usersim boardsim cfgsim mcisim cmdsim pfadmsim muxsim maintsim sim sha lz4sim bootsim; do
    python3 tests/$t.py > "results/$t.log" 2>&1
    echo "$t exit $?" >> results/summary.log
done
echo ALLDONE >> results/summary.log
echo "$SNAP"
