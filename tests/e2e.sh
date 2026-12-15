#!/bin/bash
# End-to-end: build and run real programs on QNX 8.0 in QEMU through boardless. Needs `boardless setup` done.
#   tests/e2e.sh        (about 5 minutes on an M1)
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
t() {  # t <name> <expected-exit> <expected-text-or-empty> <boardless run args...>
    local name="$1" want="$2" text="$3"; shift 3
    local s; s=$(date +%s)
    local out; out="$(./boardless run "$@" 2>&1)"; local rc=$?
    local secs=$(( $(date +%s) - s ))
    if [ "$rc" = "$want" ] && { [ -z "$text" ] || grep -qF -- "$text" <<<"$out"; }; then
        pass=$((pass+1)); printf '  ok    %-44s exit %-3s %3ss\n' "$name" "$rc" "$secs"
    else
        fail=$((fail+1)); printf '  FAIL  %-44s exit %s (wanted %s) %ss\n' "$name" "$rc" "$want" "$secs"
        tail -15 <<<"$out" | sed 's/^/        /'
    fi
}
echo "runs on QNX 8.0 (x86_64, QEMU)"
t "hello prints QNX version"                  0   "hello from QNX 8.0.0 on x86pc" examples/hello/hello.c
t "power-cut, 11 h supply: lights stay on"   0   "0 min without power"            examples/power-cut/power-cut.c
t "power-cut, 4 h supply: battery runs flat" 1   "333 min without power"          examples/power-cut/power-cut.c -- -s 2,10,2,10 -t 2
t "args with spaces and quotes, exit 7"      7   "arg2=[two words]"               tests/cases/exit-seven.c -- one "two words" "it's"
t "can write files in its working directory" 0   "wrote and read back ok"         tests/cases/writes-cwd.c
t "reading stdin gets EOF, not a hang"       0   "stdin: 0 bytes"                 -t 90 tests/cases/reads-stdin.c
t "compiler flags pass through (-D, -I)"     7   "arg1=[x]"                       -DUNUSED=1 -Itests tests/cases/exit-seven.c -- x
echo "must refuse or catch"
t "bad usage on target is reported (exit 2)" 2   "must be whole hours"            examples/power-cut/power-cut.c -- -s 5,5
t "compile error: no boot (exit 2)"          2   "build failed"                   tests/cases/does-not-compile.c
t "program never exits: timeout (exit 124)"  124 "no exit marker"                 -t 60 tests/cases/never-exits.c
t "absolute path refused (exit 2)"           2   "relative to this directory"     /tmp/x.c
echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
