#!/bin/bash
# Runs a frozen list of outside programs (eval/ports.md is set A, eval/ports-b.md is set B). Each program
# is built two ways from the same upstream source: natively on the Mac with Apple clang (the reference),
# and through boardless for QNX 8.0 on QEMU. Both run under the same I/O as boardless gives a program on the
# target: stdin empty, stdout and stderr on a terminal, a new empty working directory. Then compared.
#   eval/run-ports.sh a|b <dir-with-sources>      writes eval/results-a.md or eval/results-b.md
# shellcheck disable=SC2207,SC2018,SC2019  # word-splits `ls` of upstream .c names (none has a space); a-z is the set letter
set -uo pipefail
SET="${1:?usage: eval/run-ports.sh a|b <sources-dir>}"
SRC="$(cd "${2:?usage: eval/run-ports.sh a|b <sources-dir>}" && pwd)"
HERE="$(cd "$(dirname "$0")" && pwd)"
BOARDLESS="$HERE/../boardless"
OUT="$HERE/results-$SET.md"
TMP="$(mktemp -d)"

# Each case sets: name, dir (under SRC), files (flags and sources for boardless, as frozen), argv (program
# arguments), mode (full | bench), and refonly (extra flags for the Mac reference build only).
case_zlib()   { name="zlib v1.3.2"; dir=zlib; mode=full
                files=(-I. test/example.c adler32.c compress.c crc32.c deflate.c gzclose.c gzlib.c gzread.c gzwrite.c infback.c inffast.c inflate.c inftrees.c trees.c uncompr.c zutil.c)
                # zlib's configure sets this on macOS; Apple clang rejects the implicit close() without it.
                argv=(); refonly=(-DHAVE_UNISTD_H); }
case_cjson()  { name="cJSON v1.7.19"; dir=cJSON; mode=full; files=(cJSON.c test.c); argv=(); refonly=(); }
case_sqlite() { name="SQLite 3.55.0"; dir=sqlite; mode=full; files=(-DSQLITE_OMIT_LOAD_EXTENSION shell.c sqlite3.c)
                argv=(:memory: 'select count(*), sum(value), total(value*value) from generate_series(1,1000); select sqlite_version();'); refonly=(); }
case_lua()    { name="Lua v5.5.1"; dir=lua; mode=full; files=(-DLUA_USE_POSIX onelua.c); refonly=()
                argv=(-e 'local t={5,3,9,1}; table.sort(t); print(table.concat(t,",")); print(string.format("%5.2f|%d|%x", math.pi, 7//2, 255)); print(2^53, math.maxinteger, 7.0//2, 3 % -2); local co=coroutine.wrap(function() for i=1,3 do coroutine.yield(i*i) end end); print(co(),co(),co()); print(utf8.char(72,228,8364), utf8.len("h\u{E4}l")); print(_VERSION)'); }
case_lz4()    { name="LZ4 v1.11.1"; dir=lz4; mode=bench; refonly=(); argv=(-b1 -i1)
                files=(-Ilib lib/lz4.c lib/lz4hc.c lib/lz4frame.c lib/xxhash.c programs/bench.c programs/lorem.c programs/lz4cli.c programs/lz4io.c programs/threadpool.c programs/timefn.c programs/util.c); }
case_zstd()   { name="zstd v1.6.0"; dir=zstd; mode=bench; refonly=(); argv=(-b1 -i1)
                files=(-Ilib -Ilib/common -DZSTD_DISABLE_ASM programs/zstdcli.c programs/benchfn.c programs/benchzstd.c programs/datagen.c programs/dibio.c programs/fileio_asyncio.c programs/fileio.c programs/lorem.c programs/timefn.c programs/util.c programs/zstdcli_trace.c)
                local d; for d in common compress decompress dictBuilder; do files+=( $(cd "$SRC/zstd" && ls lib/$d/*.c) ); done; }
case_yaml()   { name="libyaml 0.2.7 (test-reader)"; dir=libyaml; mode=full; refonly=(); argv=()
                files=(-Iinclude -DYAML_VERSION_MAJOR=0 -DYAML_VERSION_MINOR=2 -DYAML_VERSION_PATCH=7 '-DYAML_VERSION_STRING="0.2.7"' tests/test-reader.c $(cd "$SRC/libyaml" && ls src/*.c)); }
case_junpack(){ name="jansson v2.15.1 (test_unpack)"; dir=jansson; mode=full; refonly=(); argv=()
                files=(-Isrc -Iandroid -DHAVE_STDINT_H test/suites/api/test_unpack.c $(cd "$SRC/jansson" && ls src/*.c)); }
case_jobject(){ name="jansson v2.15.1 (test_object)"; dir=jansson; mode=full; refonly=(); argv=()
                files=(-Isrc -Iandroid -DHAVE_STDINT_H test/suites/api/test_object.c $(cd "$SRC/jansson" && ls src/*.c)); }

case "$SET" in
    a) CASES=(case_zlib case_cjson case_sqlite case_lua case_lz4); PLAN=ports.md ;;
    b) CASES=(case_zstd case_yaml case_junpack case_jobject); PLAN=ports-b.md ;;
    *) echo "usage: eval/run-ports.sh a|b <sources-dir>" >&2; exit 2 ;;
esac

# Normalise terminal output: drop the "^D" + 2 backspaces that `script` echoes on line 1, CRs at line ends; bench mode keeps
# only "<input bytes> -> <output bytes> (<ratio>)" from the last result line (speeds differ).
norm()  { perl -pe 's/^(\^D|\x04)?\x08\x08// if $. == 1; s/\r$//'; }
bench() { LC_ALL=C tr '\r' '\n' | grep -oE '[0-9]+ -> +[0-9]+ \(x?[0-9.]+\)' | tail -1 | tr -s ' '; }

{
  echo "# Results: set $(tr a-z A-Z <<<"$SET"), outside programs on QNX 8.0 through boardless"
  echo
  echo "Run $(date '+%Y-%m-%d %H:%M %Z') on $(sysctl -n machdep.cpu.brand_string 2>/dev/null || uname -m), macOS $(sw_vers -productVersion 2>/dev/null || uname -r). Plan and pass rule frozen before the run: \`eval/$PLAN\`."
  echo "Reference: the same source built with $(cc --version | head -1 | sed 's/ (.*//') and run natively on the Mac, under the same I/O."
  echo
  echo "| Program | Builds with qcc | Exit on QNX (Mac) | Output matches Mac | Wall time | Result |"
  echo "|---|---|---|---|---|---|"
} > "$OUT"
notes="" passed=0 n=0
for c in "${CASES[@]}"; do
  $c; n=$((n+1)); key="$dir-$n"
  echo "== $name" >&2
  # Mac reference: build, then run under a pty with stdin from /dev/null, in a new empty directory.
  ref="$TMP/$key-mac"; refdir="$(mktemp -d "$TMP/$key-run.XXXX")"
  if (cd "$SRC/$dir" && cc -O2 -w ${refonly[@]+"${refonly[@]}"} -o "$ref" "${files[@]}" -lm) >"$TMP/$key-mac-build.log" 2>&1; then
    (cd "$refdir" && script -q /dev/null sh -c 'exec "$@" </dev/null 2>&1' sh "$ref" ${argv[@]+"${argv[@]}"} </dev/null) 2>&1 | norm >"$TMP/$key-mac.out"
    ref_rc=${PIPESTATUS[0]}
  else
    ref_rc="no build"; echo "reference build failed:" >"$TMP/$key-mac.out"; tail -5 "$TMP/$key-mac-build.log" >>"$TMP/$key-mac.out"
  fi
  s=$(date +%s)
  (cd "$SRC/$dir" && "$BOARDLESS" run -t 240 "${files[@]}" -- ${argv[@]+"${argv[@]}"}) 2>"$TMP/$key-qnx.err" | norm >"$TMP/$key-qnx.out"
  rc=${PIPESTATUS[0]}
  secs=$(( $(date +%s) - s ))
  built=yes; grep -q "build failed" "$TMP/$key-qnx.err" && built=no
  if [ "$mode" = bench ]; then
    a="$(bench <"$TMP/$key-mac.out")"; b="$(bench <"$TMP/$key-qnx.out")"
    if [ -n "$a" ] && [ "$a" = "$b" ]; then same="yes: \`$b\`"; else same="no (Mac \`$a\`, QNX \`$b\`)"; fi
  else
    lines=$(wc -l <"$TMP/$key-qnx.out" | tr -d ' ')
    if cmp -s "$TMP/$key-mac.out" "$TMP/$key-qnx.out"; then same="yes, $lines lines"; else same="no"; fi
  fi
  if [ "$built" = yes ] && [ "$rc" = 0 ] && [ "$ref_rc" = 0 ] && [[ "$same" == yes* ]]; then result=PASS; passed=$((passed+1)); else result=MISS; fi
  echo "| $name | $built | $rc ($ref_rc) | $same | ${secs}s | **$result** |" >>"$OUT"
  if [ "$result" = MISS ]; then
    notes+=$'\n'"### $name: miss"$'\n\n```\n'"$(sed 's/\x1b\[[0-9;]*m//g' "$TMP/$key-qnx.err" | tail -6)"$'\n--- diff: Mac reference (<) vs QNX (>) ---\n'"$(diff "$TMP/$key-mac.out" "$TMP/$key-qnx.out" | head -20)"$'\n```\n'
  fi
  { echo; echo "### $name"; echo; echo '```'; LC_ALL=C tr '\r' '\n' <"$TMP/$key-qnx.out" | grep -v '^ *$' | head -12; echo '```'; } >>"$TMP/outputs.md"
done
{
  echo
  echo "**$passed of $n pass.**"
  echo "$notes"
  echo
  echo "## Output on QNX (first 12 non-empty lines each)"
  cat "$TMP/outputs.md"
} >>"$OUT"
cat "$OUT"
echo "(work files: $TMP)" >&2
