# Results: set A, outside programs on QNX 8.0 through qnxmac

Run 2026-12-15 03:14 WAT on Apple M1, macOS 26.6.2. Plan and pass rule frozen before the run: `eval/ports.md`.
Reference: the same source built with Apple clang version 21.0.0 and run natively on the Mac, under the same I/O.

| Program | Builds with qcc | Exit on QNX (Mac) | Output matches Mac | Wall time | Result |
|---|---|---|---|---|---|
| zlib v1.3.2 | yes | 0 (0) | no | 45s | **MISS** |
| cJSON v1.7.19 | yes | 0 (0) | no | 32s | **MISS** |
| SQLite 3.55.0 | yes | 0 (0) | no | 78s | **MISS** |
| Lua v5.5.1 | yes | 0 (0) | no | 39s | **MISS** |
| LZ4 v1.11.1 | yes | 0 (0) | yes: `10000000 -> 4658239 (2.147)` | 45s | **PASS** |

**1 of 5 pass.**

### zlib v1.3.2: miss

```
[qnxmac] qcc -Vgcc_ntox86_64 -I. test/example.c adler32.c compress.c crc32.c deflate.c gzclose.c gzlib.c gzread.c gzwrite.c infback.c inffast.c inflate.c inftrees.c trees.c uncompr.c zutil.c
[qnxmac] built example for QNX 8.0 x86_64 in 12.3s
[qnxmac] QEMU image ready in 10.6s
[qnxmac] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[qnxmac] example exited with 0 (boot + run 20.2s; console: ~/.qnxmac/run/console.log)
--- diff: Mac reference (<) vs QNX (>) ---
1c1
< ^Dzlib version 1.3.2 = 0x1320, compile flags = 0xa9
---
> zlib version 1.3.2 = 0x1320, compile flags = 0xa9
```

### cJSON v1.7.19: miss

```
[qnxmac] qcc -Vgcc_ntox86_64 cJSON.c test.c
[qnxmac] built cJSON for QNX 8.0 x86_64 in 2.3s
[qnxmac] QEMU image ready in 10.7s
[qnxmac] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[qnxmac] cJSON exited with 0 (boot + run 17.8s; console: ~/.qnxmac/run/console.log)
--- diff: Mac reference (<) vs QNX (>) ---
1c1
< ^DVersion: 1.7.19
---
> Version: 1.7.19
```

### SQLite 3.55.0: miss

```
[qnxmac] qcc -Vgcc_ntox86_64 -DSQLITE_OMIT_LOAD_EXTENSION shell.c sqlite3.c
[qnxmac] built shell for QNX 8.0 x86_64 in 46.5s
[qnxmac] QEMU image ready in 11.4s
[qnxmac] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[qnxmac] shell exited with 0 (boot + run 19.4s; console: ~/.qnxmac/run/console.log)
--- diff: Mac reference (<) vs QNX (>) ---
1c1
< ^D╭──────────┬────────────┬────────────────────╮
---
> ╭──────────┬────────────┬────────────────────╮
```

### Lua v5.5.1: miss

```
  325 |     TValue res;
      |            ^~~
[qnxmac] built onelua for QNX 8.0 x86_64 in 7.9s
[qnxmac] QEMU image ready in 11.4s
[qnxmac] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[qnxmac] onelua exited with 0 (boot + run 18.2s; console: ~/.qnxmac/run/console.log)
--- diff: Mac reference (<) vs QNX (>) ---
1c1
< ^D1,3,5,9
---
> 1,3,5,9
```


## Output on QNX (first 12 non-empty lines each)

### zlib v1.3.2

```
zlib version 1.3.2 = 0x1320, compile flags = 0xa9
uncompress(): hello, hello!
gzread(): hello, hello!
gzgets() after gzseek:  hello!
inflate(): hello, hello!
large_inflate(): OK
after inflateSync(): hello, hello!
inflate with dictionary: hello, hello!
```

### cJSON v1.7.19

```
Version: 1.7.19
{
	"name":	"Jack (\"Bee\") Nimble",
	"format":	{
		"type":	"rect",
		"width":	1920,
		"height":	1080,
		"interlace":	false,
		"frame rate":	24
	}
}
["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
```

### SQLite 3.55.0

```
╭──────────┬────────────┬────────────────────╮
│ count(*) │ sum(value) │ total(value*value) │
╞══════════╪════════════╪════════════════════╡
│     1000 │     500500 │        333833500.0 │
╰──────────┴────────────┴────────────────────╯
╭──────────────────╮
│ sqlite_version() │
╞══════════════════╡
│ 3.55.0           │
╰──────────────────╯
```

### Lua v5.5.1

```
1,3,5,9
 3.14|3|ff
9007199254740992.0	9223372036854775807	3.0	-1
1	4	9
Hä€	3
Lua 5.5
```

### LZ4 v1.11.1

```
 |-Lorem ipsum       :  10000000 ->
 /-Lorem ipsum       :  10000000 ->   4658239 (2.147),  74.3 MB/s
 =-Lorem ipsum       :  10000000 ->   4658239 (2.147),  74.3 MB/s,  230.3 MB/s
 =-Lorem ipsum       :  10000000 ->
 \-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.2 MB/s
 |-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.2 MB/s,  231.5 MB/s
 |-Lorem ipsum       :  10000000 ->
 /-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.2 MB/s
 =-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.2 MB/s,  231.5 MB/s
 1#
```
