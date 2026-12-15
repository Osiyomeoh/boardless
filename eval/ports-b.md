# Outside programs, set B (held out)

Frozen Tue 2026-12-15 03:07 Lagos (UTC+1). Not yet built or run with qnxmac. Set A (`ports.md`) found two
qnxmac bugs on its first run, and fixing them means set A is no longer held out. Set B stays unrun
until those fixes are final, then runs once, and that run is the number we report.

All four projects are in QNX's ports list (github.com/qnx-ports/build-files, `ports/`). Picked because they
build with one compiler command and test themselves without input files or a network.

**Pass rule, same as set A.** A program passes only if all three hold: (1) qnxmac builds it with `qcc`
and no edits to the upstream source; (2) it runs on QNX 8.0 in QEMU and exits 0; (3) its output matches
the same source built with Apple clang and run natively on the Mac. Both sides run under the same I/O:
stdin is empty (/dev/null), stdout and stderr go to a terminal, and the working directory is a new, empty one.

| # | Project, tag | Files given to qnxmac | Run | Compared |
|---|---|---|---|---|
| 1 | zstd v1.6.0 (github.com/facebook/zstd) | `programs/zstdcli.c` + the other `programs/*.c` + `lib/{common,compress,decompress,dictBuilder}/*.c`, `-Ilib -Ilib/common -DZSTD_DISABLE_ASM` | `-b1 -i1` (built-in benchmark on generated data) | exit code, and the size and ratio in the result line (speeds differ) |
| 2 | libyaml 0.2.7 (github.com/yaml/libyaml) | `tests/test-reader.c src/*.c`, `-Iinclude` and the four `YAML_VERSION_*` defines from its CMakeLists.txt | no arguments (libyaml's own reader test) | full output |
| 3 | jansson v2.15.1 (github.com/akheron/jansson) | `test/suites/api/test_unpack.c src/*.c`, `-Isrc -Iandroid -DHAVE_STDINT_H` | no arguments (jansson's own API test) | full output |
| 4 | jansson v2.15.1 | `test/suites/api/test_object.c src/*.c`, same flags | no arguments | full output |
