#!/bin/bash
# Program arguments reach QNX through mkqnximage, which runs post_start.custom through the C preprocessor.
# This pushes awkward arguments through mkqnximage's own preprocess step and checks they come out
# unchanged. Needs `boardless setup` done (it uses the SDP in the container); no QEMU boot, a few seconds.
#   tests/args-preprocess.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
# shellcheck disable=SC1091
[ -f "$HOME/.boardless/config" ] && . "$HOME/.boardless/config"
docker run --rm --platform linux/amd64 -v "${VOLUME:-boardless-home}:/home/qnx" -v "$PWD/container:/opt/boardless:ro" \
    "${IMAGE:-boardless:24.04}" bash -c '
source ~/qnx800/qnxsdp-env.sh >/dev/null
source /opt/boardless/boardless-inside; set +eu
export TOOL_DIR=~/qnx800/host/common/mkqnximage
args=("7//2" "a/*b*/c" "unix" "linux" "__QNX__" "x86_64" "__LINE__" "back\\slash" "star*" "#hash"
      "it'"'"'s" "\"dq\"" "\$HOME" "%5.2f|%d" "h\\u{E4}l" "__BOOT_TYPE__" "two words" ""
      "\$(echo x)" "\`echo x\`" "a;echo x" "a|b" "a&&b" ">x")
W=$(mktemp -d); write_snippets "$W" /x/app app "${args[@]}"
cd "$W" && bash "$TOOL_DIR/preprocess" local/snippets/post_start.custom out.sh
line=$(grep "^/data/app" out.sh); line=${line% </dev/null}
eval "set -- ${line#/data/app }"
pass=0 fail=0 i=0
[ $# = ${#args[@]} ] || { echo "  FAIL  argument count: sent ${#args[@]}, got $#"; fail=1; }
for a in "${args[@]}"; do
    i=$((i+1)); got="${!i-}"
    if [ "$got" = "$a" ]; then pass=$((pass+1)); else fail=$((fail+1)); printf "  FAIL  [%s] became [%s]\n" "$a" "$got"; fi
done
echo "  arguments through mkqnximage preprocess: $pass unchanged, $fail changed"
[ $fail = 0 ]' 2> >(grep -v "requested image" >&2)
