# Outside programs run through qnxmac

Frozen Tue 2026-12-15 02:57 Lagos (UTC+1), before any of these was built or run with qnxmac.

**What this tests.** Can qnxmac build and run real C projects on QNX 8.0 that it was not written for?
Each project below is also in QNX's own ports list (github.com/qnx-ports/build-files, `ports/`), so QNX
has shown it can run on QNX. The open question is whether qnxmac's one-command path reproduces that on a Mac.

**Pass rule, fixed now.** A project passes only if all three hold:
1. qnxmac builds it with `qcc` and no edits to the upstream source;
2. it boots and runs on QNX 8.0 in QEMU and exits 0;
3. its output matches the same upstream source built natively on the Mac (Apple clang) and run with the
   same arguments. Where the output contains timings, only the deterministic part is compared, as noted.

The reference is the upstream program itself on another OS, not anything we wrote. Every miss is reported,
including misses caused by qnxmac.

| # | Project, tag | Files given to qnxmac | Run | Compared |
|---|---|---|---|---|
| 1 | zlib v1.3.2 (github.com/madler/zlib) | `test/example.c` + the library `*.c` in the root, `-I.` | `example` (zlib's own self-test) | full stdout |
| 2 | cJSON v1.7.19 (github.com/DaveGamble/cJSON) | `cJSON.c test.c` | `test` (cJSON's own demo/test program) | full stdout |
| 3 | SQLite 3.55.0 amalgamation (sqlite.org/2026/sqlite-amalgamation-3550000.zip) | `shell.c sqlite3.c` | `:memory:` with a fixed query: generate_series 1..1000, count, sum, total of squares, sqlite_version() | full stdout |
| 4 | Lua v5.5.1 (github.com/lua/lua) | `onelua.c`, `-DLUA_USE_POSIX` | `-e` with a fixed script: string.format, integer/float math, coroutines, table.sort, utf8 | full stdout |
| 5 | LZ4 v1.11.1 (github.com/lz4/lz4) | `lib/*.c programs/*.c`, `-Ilib` | `-b1 -i1` (built-in benchmark on generated sample data) | exit code, and the compression ratio in the result line (speeds differ) |

Results: `eval/results.md`, written by `eval/run-ports.sh`.
