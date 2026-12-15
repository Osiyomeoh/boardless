# Results: set A, outside programs on QNX 8.0 through qnxmac

Run 2026-12-15 03:19 WAT on Apple M1, macOS 26.6.2. Plan and pass rule frozen before the run: `eval/ports.md`.
Reference: the same source built with Apple clang version 21.0.0 and run natively on the Mac, under the same I/O.

| Program | Builds with qcc | Exit on QNX (Mac) | Output matches Mac | Wall time | Result |
|---|---|---|---|---|---|
| zlib v1.3.2 | yes | 0 (0) | yes, 8 lines | 40s | **PASS** |
| cJSON v1.7.19 | yes | 0 (0) | yes, 48 lines | 30s | **PASS** |
| SQLite 3.55.0 | yes | 0 (0) | yes, 10 lines | 75s | **PASS** |
| Lua v5.5.1 | yes | 0 (0) | yes, 6 lines | 34s | **PASS** |
| LZ4 v1.11.1 | yes | 0 (0) | yes: `10000000 -> 4658239 (2.147)` | 44s | **PASS** |

**5 of 5 pass.**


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
 /-Lorem ipsum       :  10000000 ->   4658239 (2.147),  77.4 MB/s
 =-Lorem ipsum       :  10000000 ->   4658239 (2.147),  77.4 MB/s,  221.0 MB/s
 =-Lorem ipsum       :  10000000 ->
 \-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.6 MB/s
 |-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.6 MB/s,  249.6 MB/s
 |-Lorem ipsum       :  10000000 ->
 /-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.6 MB/s
 =-Lorem ipsum       :  10000000 ->   4658239 (2.147), 123.6 MB/s,  249.6 MB/s
 1#
```
