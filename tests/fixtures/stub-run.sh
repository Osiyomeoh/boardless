#!/bin/bash
# Stands in for `boardless-inside run` in tests/test_sheet.py. It prints the messages cmd_run in
# container/boardless-inside prints, in the same order and with the same colour codes, with short pauses.
#   bad.c   fails to build (exit 2)
#   slow.c  starts a `timeout`-wrapped sleep, as cmd_run starts QEMU, so Stop has something to kill
#   other   prints its arguments and exits 3, or 0 when the arguments are exactly `fixed` (after a second, so a
#           test can see the run lock held while the explainer checks Claude's suggestion)
say() { printf '\033[2m[boardless]\033[0m %s\n' "$*" >&2; }
die() { printf '\033[31m[boardless]\033[0m %s\n' "$1" >&2; exit "${2:-1}"; }
srcs=() args=()
while [ $# -gt 0 ]; do
    case "$1" in
        -t) shift ;;
        --) shift; args=("$@"); break ;;
        *) srcs+=("$1") ;;
    esac
    shift
done
name="$(basename "${srcs[0]}" .c)"
say "qcc -Vgcc_ntox86_64 ${srcs[*]}"
if [ "$name" = bad ]; then
    echo "./bad.c:3:1: error: expected ';' before '}' token" >&2
    die "build failed" 2
fi
sleep 0.2; say "built $name for QNX 8.0 x86_64 in 0.2s"
sleep 0.1; say "QEMU image ready in 0.1s"
say "booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)"
if [ "$name" = slow ]; then timeout 60 sleep 30 & wait; fi
echo "hello from the stub"
printf 'args:'; printf ' %s|' ${args[@]+"${args[@]}"}; echo
if [ "${args[*]-}" = fixed ]; then
    sleep 1; say "$name exited with 0 (boot + run 1.3s; console: ~/.boardless/run/console.log)"; exit 0
fi
say "$name exited with 3 (boot + run 0.3s; console: ~/.boardless/run/console.log)"
exit 3
