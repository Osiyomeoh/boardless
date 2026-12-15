#!/bin/bash
# Unit tests for boardless's host and container scripts. No Docker, QNX SDP or licence needed.
# shellcheck disable=SC2016,SC2034,SC1091  # check() evals its single-quoted conditions on purpose
#   tests/run-tests.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
ok()  { pass=$((pass+1)); printf '  ok    %s\n' "$1"; }
bad() { fail=$((fail+1)); printf '  FAIL  %s\n' "$1"; [ -n "${2:-}" ] && printf '        %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "$2"; fi; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "host: boardless"
# shellcheck source=../boardless
BOARDLESS_HOME="$TMP/home" source ./boardless; set +eu
mac="$(gen_mac)"; mid="$(gen_machine_id)"
check "MAC is locally administered unicast 02:xx:xx:xx:xx:xx" '[[ "$mac" =~ ^02(:[0-9a-f]{2}){5}$ ]]'
check "machine-id is 32 hex characters" '[[ "$mid" =~ ^[0-9a-f]{32}$ ]]'
check "two MACs differ" '[ "$(gen_mac)" != "$(gen_mac)" ]'
ensure_identity; first="$(cat "$TMP/home/mac")"; ensure_identity
check "identity is created once and then kept (node-locked licence)" '[ "$(cat "$TMP/home/mac")" = "$first" ] && [ -s "$TMP/home/machine-id" ]'
out="$(./boardless run /etc/passwd 2>&1)"; rc=$?
check "run refuses absolute source paths (exit 2)" '[ $rc = 2 ] && [[ "$out" == *"relative to this directory"* ]]'
out="$(./boardless run ../x.c 2>&1)"; rc=$?
check "run refuses paths outside the current directory (exit 2)" '[ $rc = 2 ]'
# Found Dec 15 by the run sheet's tests: die printed "$*", so the exit code showed at the end of the message.
check "die prints the message without its exit code" '[[ "$out" != *" 2" ]]'
check "unknown command prints usage and exits 2" './boardless frobnicate >/dev/null 2>&1; [ $? = 2 ]'
check "help shows the run command" './boardless --help | grep -q "boardless run"'
out="$(env -u AWS_BEARER_TOKEN_BEDROCK -u ANTHROPIC_API_KEY -u AWS_PROFILE -u AWS_ACCESS_KEY_ID ./boardless explain x.c 2>&1)"; rc=$?
check "explain with no Claude credential stops before Docker (exit 3)" '[ $rc = 3 ] && [[ "$out" == *AWS_BEARER_TOKEN_BEDROCK* ]]'
check "credentials go to the container by name only, never NAME=value" '[[ " ${CLAUDE_ENV[*]} " != *=* ]] && [[ " ${CLAUDE_ENV[*]} " == *" -e AWS_BEARER_TOKEN_BEDROCK "* ]]'
# AWS_PROFILE: a stand-in `aws` answers for profile "good" only. The secret ends in "=", as real ones can.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/aws" <<'STUB'
#!/bin/bash
case "$*" in
"configure export-credentials --profile good --format env-no-export") printf 'AWS_ACCESS_KEY_ID=AKIDFAKE01\nAWS_SECRET_ACCESS_KEY=fake/secret+x=\nAWS_SESSION_TOKEN=tok==\n' ;; # gitleaks:allow (made up for the tests)
"configure get region --profile good") echo us-west-2 ;;
*) exit 255 ;;
esac
STUB
chmod +x "$TMP/bin/aws"
got="$(env -u AWS_ACCESS_KEY_ID -u AWS_SECRET_ACCESS_KEY -u AWS_SESSION_TOKEN -u AWS_REGION -u AWS_DEFAULT_REGION \
    -u AWS_BEARER_TOKEN_BEDROCK PATH="$TMP/bin:$PATH" AWS_PROFILE=good BOARDLESS_HOME="$TMP/home" bash -c \
    'source ./boardless; set +eu; profile_keys && printf "%s|%s|%s|%s" "$AWS_ACCESS_KEY_ID" "$AWS_SECRET_ACCESS_KEY" "$AWS_SESSION_TOKEN" "$AWS_REGION"')"
check "AWS_PROFILE: keys come from the AWS CLI whole, region from the profile" '[ "$got" = "AKIDFAKE01|fake/secret+x=|tok==|us-west-2" ]'
out="$(env -u AWS_ACCESS_KEY_ID -u AWS_BEARER_TOKEN_BEDROCK -u ANTHROPIC_API_KEY PATH="$TMP/bin:$PATH" AWS_PROFILE=missing ./boardless explain x.c 2>&1)"; rc=$?
check "AWS_PROFILE with no keys stops before Docker (exit 3), no key printed" '[ $rc = 3 ] && [[ "$out" == *"AWS_PROFILE=missing"* ]] && [[ "$out" != *fake/secret* ]]'
check "AWS keys go to the container by name too" '[[ " ${CLAUDE_ENV[*]} " == *" -e AWS_SECRET_ACCESS_KEY "* ]] && [[ " ${CLAUDE_ENV[*]} " == *" -e AWS_SESSION_TOKEN "* ]] && [[ " ${CLAUDE_ENV[*]} " != *=* ]]'
check "a file named explain is not explain mode" '! grep -q "\"\$1\" = explain\|\${1:-}\" = explain" boardless'
unset DOCKER_CLI_HINTS
# shellcheck disable=SC2317,SC2329  # the stub is called through dock (SC2329 is shellcheck 0.11's name for it)
docker() { printf '%s\n' "${DOCKER_CLI_HINTS-unset}"; }
hints="$(dock -- true 2>/dev/null)"; unset -f docker
check "docker runs with its CLI hints off (no 'What's next' advert after a non-zero exit)" '[ "$hints" = false ]'
check "help shows the sheet command" './boardless --help | grep -q "boardless sheet"'
out="$(./boardless sheet 80 2>&1)"; rc=$?
check "sheet refuses a port below 1024 (exit 2)" '[ $rc = 2 ] && [[ "$out" == *"1024 to 65535"* ]]'
check "sheet refuses a port that isn't a number (exit 2)" './boardless sheet 7788x >/dev/null 2>&1; [ $? = 2 ]'
# shellcheck disable=SC2317,SC2329  # called through need_docker, need_image and dock
docker() { case "$1" in info|image) return 0 ;; esac; printf 'arg:%s\n' "$@"; printf 'env-key:%s\n' "${BOARDLESS_SHEET_TOKEN:-}"; }
out="$(mkdir -p "$TMP/progs" && cd "$TMP/progs" && cmd_sheet 7799 2>/dev/null)"; unset -f docker
url="$(grep '^http' <<<"$out")"; key="${url#*#}"
check "sheet prints a loopback address with a fresh 48-hex key" '[[ "$url" =~ ^http://127\.0\.0\.1:7799/#[0-9a-f]{48}$ ]]'
check "sheet publishes the port on 127.0.0.1 only" 'grep -qx "arg:127.0.0.1:7799:7788" <<<"$out" && ! grep -qx "arg:7799:7788" <<<"$out"'
check "sheet runs the server under --init (reaps a stopped run)" 'grep -qx "arg:--init" <<<"$out" && grep -qx "arg:/opt/boardless/boardless-sheet" <<<"$out"'
check "sheet passes the key in the environment, not in docker's arguments" 'grep -qx "env-key:$key" <<<"$out" && grep -qx "arg:BOARDLESS_SHEET_TOKEN" <<<"$out" && ! grep "^arg:" <<<"$out" | grep -q "$key"'
check "sheet names the folder it serves" 'grep -qx "arg:BOARDLESS_SHEET_DIR=progs" <<<"$out"'

echo "container: boardless-inside"
# shellcheck source=../container/boardless-inside
source ./container/boardless-inside; set +eu

# QNX Software Center writes its whole command line to ~/.qnx/swupdate/.metadata/.log. Found Dec 15: the
# Gate 0 runs left the myQNX password there in plain text, 22 times. This stub logs the same way.
H="$TMP/setup"; mkdir -p "$H/qsc"
cat > "$H/qsc/qnxsoftwarecenter_clt" <<'STUB'
#!/bin/bash
mkdir -p "$HOME/.qnx/swupdate/.metadata"
printf '!SESSION\nCommand-line arguments:  -os linux -ws gtk -arch x86_64 %s\n' "$*" >> "$HOME/.qnx/swupdate/.metadata/.log"
printf 'INFO args: %s\n' "$*" >> "$HOME/.qnx/swupdate/qnxsoftwarecenter-0.log"
case " $* " in *" -$STUB_FAIL "*) exit 1 ;; esac
case " $* " in *" -installBaseline "*) mkdir -p "$H/qnx800" && touch "$H/qnx800/qnxsdp-env.sh" ;; esac
STUB
chmod +x "$H/qsc/qnxsoftwarecenter_clt"
login=$'me@example.com\nPw9-zebra lantern\nKEY-7Q4X-TEST\n'
setup_in() { (set -e; export HOME="$H" H STUB_FAIL="${1:-none}"; SDP="$H/qnx800" QSC_DIR="$H/qsc" QSC_LOGS="$H/.qnx/swupdate"; cmd_setup) <<<"$login" >/dev/null 2>&1; }
leaked() { grep -rqE 'zebra|lantern|7Q4X' "$H/.qnx"; }
setup_in; rc=$?
check "setup installs with a stub Software Center" '[ $rc = 0 ] && [ -f "$H/qnx800/qnxsdp-env.sh" ]'
check "setup leaves no password or licence key in Software Center's logs" '! leaked && grep -qF -- "-myqnx.password *** -syncLicenseKeys" "$H/.qnx/swupdate/.metadata/.log"'
mv "$H" "$TMP/setup-ok"; mkdir -p "$H"; cp -R "$TMP/setup-ok/qsc" "$H/"
setup_in mirror; rc=$?
check "setup redacts the logs when Software Center fails too" '[ $rc != 0 ] && grep -q -- "-mirror" "$H/.qnx/swupdate/.metadata/.log" && ! leaked'
mkdir -p "$TMP/old/.metadata"
printf 'Command-line arguments:  -myqnx.user a@b.c -myqnx.password OldSecret1 -addLicenseKey ABCD-EFGH -mirror\n' > "$TMP/old/.metadata/.log"
printf -- '-myqnx.password OldSecret1\n' > "$TMP/old/state.bin"
scrub_logs "$TMP/old"
check "scrub_logs redacts a password an earlier run left behind" '! grep -q "OldSecret1\|ABCD-EFGH" "$TMP/old/.metadata/.log" && grep -qF -- "-myqnx.password *** -addLicenseKey *** -mirror" "$TMP/old/.metadata/.log"'
check "scrub_logs leaves files that are not logs alone" 'grep -q OldSecret1 "$TMP/old/state.bin"'

args=("plain" "two words" "it's" '$HOME' "a;b")
q=""; for a in "${args[@]}"; do q+=" $(shell_quote "$a")"; done
back="$(sh -c "for x in $q; do printf '%s|' \"\$x\"; done")"
check "shell_quote round-trips spaces, quotes, \$ and ;" '[ "$back" = "plain|two words|it'"'"'s|\$HOME|a;b|" ]'

write_snippets "$TMP/w" /home/qnx/.boardless/run/app app -s "2,10,2,10" "x y"
df="$(cat "$TMP/w/local/snippets/data_files.custom")"
ps="$(cat "$TMP/w/local/snippets/post_start.custom")"
check "data_files.custom puts the binary at /data/<name>, mode 755" '[ "$df" = "[uid=0 gid=0 perms=755] app=/home/qnx/.boardless/run/app" ]'
check "post_start.custom runs it with quoted args" 'grep -qxF "/data/app '"'"'-s'"'"' '"'"'2,10,2,10'"'"' '"'"'x y'"'"' </dev/null" <<<"$ps"'
check "post_start.custom prints start and exit markers" 'grep -qxF "echo \"@@boardless start@@\"" <<<"$ps" && grep -qxF "echo \"@@boardless exit=\$?@@\"" <<<"$ps"'
# Found by the first outside-programs run: the target boots with cwd / (read-only), and stdin is the serial
# console, which nothing ever types into, so a program that reads stdin waited for the timeout.
check "post_start.custom runs the program in a new writable directory on /data" 'grep -qF "mkdir -p /data/var/tmp/boardless" <<<"$ps" && grep -qF "cd /data/var/tmp/boardless" <<<"$ps"'
check "post_start.custom gives the program an empty stdin" 'grep -qE "^/data/app .*</dev/null$" <<<"$ps"'
check "the program line comes after the cd and before the exit marker" '[ "$(grep -n "cd /data/var/tmp/boardless" <<<"$ps" | cut -d: -f1)" -lt "$(grep -n "^/data/app" <<<"$ps" | cut -d: -f1)" ] && [ "$(grep -n "^/data/app" <<<"$ps" | cut -d: -f1)" -lt "$(grep -n "boardless exit=" <<<"$ps" | cut -d: -f1)" ]'

out="$( (cmd_run x.c -- ok --start-strip) 2>&1)"; rc=$?
check "refuses an argument mkqnximage would strip (exit 2)" '[ $rc = 2 ] && [[ "$out" == *"not supported"* ]]'
out="$( (cmd_run x.c -- "two"$'\n'"lines") 2>&1)"; rc=$?
check "refuses an argument with a newline (exit 2)" '[ $rc = 2 ] && [[ "$out" == *"not supported"* ]]'
check "accepts ordinary awkward arguments" 'check_args "7//2" "a/*b*/c" "\$HOME" "it'"'"'s" "%d|%s" 2>/dev/null'
out="$( (die "build failed" 2) 2>&1)"; rc=$?
check "container die prints the message alone and exits with the code" '[ $rc = 2 ] && [ "$out" = $'"'"'\033[31m[boardless]\033[0m build failed'"'"' ]'

# Real QNX console captured from `boardless run examples/power-cut/power-cut.c -- -s 2,10,2,10 -t 2`
out="$(read_console "$TMP/log1" 0 < tests/fixtures/console-power-cut-exit1.log 3>"$TMP/code1")"; rc=$?
check "reads exit code 1 from a real QNX console" '[ $rc = 0 ] && [ "$(cat "$TMP/code1")" = 1 ]'
check "prints only the program output by default" '[ "$(head -1 <<<"$out")" = "power-cut on QNX: supply 2,10,2,10 (ON,OFF,... hours from 00:00), 1200 Wh usable, tick 2 ms" ] && ! grep -q "Starting" <<<"$out"'
check "prints the program last line" '[ "$(tail -1 <<<"$out")" = "lowest charge 0%; 333 min without power after the battery ran flat" ]'
check "copies the whole console to the log" '[ "$(wc -l < "$TMP/log1")" -eq 49 ]'
out="$(read_console "$TMP/log2" 1 < tests/fixtures/console-power-cut-exit1.log 3>"$TMP/code2")"
check "verbose mode shows the boot log too" 'grep -q "Starting Networking" <<<"$out"'

# Gate 0 console: QNX booted but there are no boardless markers (as when a program hangs or the VM dies)
read_console "$TMP/log3" 0 < tests/fixtures/console-hello-gate0.log 3>"$TMP/code3" >/dev/null; rc=$?
check "no exit marker: returns 1 and reports no code" '[ $rc = 1 ] && [ ! -s "$TMP/code3" ]'
printf 'boot\r\n@@boardless start@@\r\nhi\r\n@@boardless exit=42@@\r\n' | read_console "$TMP/log4" 0 3>"$TMP/code4" >"$TMP/out4"
check "handles CRLF serial output and multi-digit codes" '[ "$(cat "$TMP/code4")" = 42 ] && [ "$(cat "$TMP/out4")" = hi ]'

echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
