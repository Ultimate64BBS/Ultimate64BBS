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
# every test runs at the same time in a copy of the snapshot of its own (the tests build into build/, so they must not share it);
# the slowest ones first. summary.log: "<test> exit <code> <seconds>s fails=<n>"; a test is stopped after TMO seconds (900), exit 124. Set SEQ=1 to run them one after another.
run_one() {
    t=$1
    mkdir -p "work/$t" && cp -r src tests scripts system build.sh "work/$t/" && mkdir -p "work/$t/build"
    for d in tools docs sdk examples; do [ -e "$d" ] && cp -r "$d" "work/$t/"; done
    start=$(date +%s)
    (cd "work/$t" && timeout ${TMO:-900} python3 tests/$t.py > "../../results/$t.log" 2>&1)
    code=$?
    fails=$(grep -c "FAIL" "results/$t.log")
    echo "$t exit $code $(( $(date +%s) - start ))s fails=$fails" >> results/summary.log
}
for t in boardsim cfgsim usersim twoboard profsim maintsim pfadmsim muxsim mcisim cmdsim sim bootsim lz4sim sha; do
    if [ -n "$SEQ" ]; then run_one $t; else run_one $t & fi
done
wait
rm -rf work
echo ALLDONE >> results/summary.log
echo "$SNAP"
