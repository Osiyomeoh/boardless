# Results: outside programs on QNX 8.0 through qnxmac

Run 2026-12-15 02:58 WAT on Apple M1, 26.6.2.
Plan and pass rule frozen before this run: `eval/ports.md`. Reference: same source, Apple clang, run natively on the Mac.

| Project | Builds with qcc | Exit on QNX | Matches Mac reference | Wall time | Result |
|---|---|---|---|---|---|
| zlib | yes | 1 (Mac: 127) | no | 37s | **MISS** |
| cJSON | yes | 0 (Mac: 0) | yes (48 lines) | 30s | **PASS** |
| SQLite | yes | 0 (Mac: 0) | no | 73s | **MISS** |
| Lua | yes | 1 (Mac: 1) | no | 35s | **MISS** |
| LZ4 | yes | 0 (Mac: 0) | no (Mac '', QNX '') | 42s | **MISS** |

**1 of 5 pass.**

### zlib: miss

```
[2m[qnxmac][0m qcc -Vgcc_ntox86_64 -I. test/example.c adler32.c compress.c crc32.c deflate.c gzclose.c gzlib.c gzread.c gzwrite.c infback.c inffast.c inflate.c inftrees.c trees.c uncompr.c zutil.c
[2m[qnxmac][0m built example for QNX 8.0 x86_64 in 9.7s
[2m[qnxmac][0m QEMU image ready in 9.7s
[2m[qnxmac][0m booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[2m[qnxmac][0m example exited with 1 (boot + run 15.8s; console: ~/.qnxmac/run/console.log)
--- diff Mac reference vs QNX ---
1c1,3
< eval/run-ports.sh: line 45: /var/folders/p_/vf8dhfvj36s8jw275mvm61mr0000gn/T/tmp.ptsUDt6Oju/zlib-mac: No such file or directory
---
> zlib version 1.3.2 = 0x1320, compile flags = 0xa9
> uncompress(): hello, hello!
> gzopen error
```

### SQLite: miss

```
[2m[qnxmac][0m qcc -Vgcc_ntox86_64 -DSQLITE_OMIT_LOAD_EXTENSION shell.c sqlite3.c
[2m[qnxmac][0m built shell for QNX 8.0 x86_64 in 44.7s
[2m[qnxmac][0m QEMU image ready in 10.0s
[2m[qnxmac][0m booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[2m[qnxmac][0m shell exited with 0 (boot + run 16.9s; console: ~/.qnxmac/run/console.log)
--- diff Mac reference vs QNX ---
1,2c1,10
< 1000|500500|333833500.0
< 3.55.0
---
> ╭──────────┬────────────┬────────────────────╮
> │ count(*) │ sum(value) │ total(value*value) │
> ╞══════════╪════════════╪════════════════════╡
> │     1000 │     500500 │        333833500.0 │
> ╰──────────┴────────────┴────────────────────╯
> ╭──────────────────╮
> │ sqlite_version() │
> ╞══════════════════╡
> │ 3.55.0           │
> ╰──────────────────╯
```

### Lua: miss

```
In file included from onelua.c:98:
ltm.c:325:12: note: 'res.value_.i' was declared here
  325 |     TValue res;
      |            ^~~
[2m[qnxmac][0m built onelua for QNX 8.0 x86_64 in 7.0s
[2m[qnxmac][0m QEMU image ready in 10.2s
[2m[qnxmac][0m booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[2m[qnxmac][0m onelua exited with 1 (boot + run 17.1s; console: ~/.qnxmac/run/console.log)
--- diff Mac reference vs QNX ---
1c1
< /var/folders/p_/vf8dhfvj36s8jw275mvm61mr0000gn/T/tmp.ptsUDt6Oju/lua-mac: (command line):1: unfinished string near <eof>
---
> /data/onelua: (command line):1: unfinished string near <eof>
```

### LZ4: miss

```
[2m[qnxmac][0m qcc -Vgcc_ntox86_64 -Ilib lib/lz4.c lib/lz4hc.c lib/lz4frame.c lib/xxhash.c programs/bench.c programs/lorem.c programs/lz4cli.c programs/lz4io.c programs/threadpool.c programs/timefn.c programs/util.c
[2m[qnxmac][0m built lz4 for QNX 8.0 x86_64 in 11.1s
[2m[qnxmac][0m QEMU image ready in 10.0s
[2m[qnxmac][0m booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
[2m[qnxmac][0m lz4 exited with 0 (boot + run 19.8s; console: ~/.qnxmac/run/console.log)
--- diff Mac reference vs QNX ---
4,5c4,5
<  /-Lorem ipsum       :  10000000 ->   4658239 (2.147), 225.2 MB/s
<  =-Lorem ipsum       :  10000000 ->   4658239 (2.147), 225.2 MB/s, 2976.0 MB/s
---
>  /-Lorem ipsum       :  10000000 ->   4658239 (2.147),  79.6 MB/s
>  =-Lorem ipsum       :  10000000 ->   4658239 (2.147),  79.6 MB/s,  146.7 MB/s
7,8c7,8
<  \-Lorem ipsum       :  10000000 ->   4658239 (2.147), 425.0 MB/s
<  |-Lorem ipsum       :  10000000 ->   4658239 (2.147), 425.0 MB/s, 2976.0 MB/s
---
>  \-Lorem ipsum       :  10000000 ->   4658239 (2.147), 120.0 MB/s
>  |-Lorem ipsum       :  10000000 ->   4658239 (2.147), 120.0 MB/s,  146.7 MB/s
10,11c10,11
<  /-Lorem ipsum       :  10000000 ->   4658239 (2.147), 425.0 MB/s
<  =-Lorem ipsum       :  10000000 ->   4658239 (2.147), 425.0 MB/s, 2976.0 MB/s
---
>  /-Lorem ipsum       :  10000000 ->   4658239 (2.147), 124.4 MB/s
>  =-Lorem ipsum       :  10000000 ->   4658239 (2.147), 124.4 MB/s,  146.7 MB/s
```


## Program output on QNX (first 20 lines each)

### zlib output on QNX

```
zlib version 1.3.2 = 0x1320, compile flags = 0xa9
uncompress(): hello, hello!
gzopen error
```

### cJSON output on QNX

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
[[0, -1, 0], [1, 0, 0], [0, 0, 1]]
{
	"Image":	{
		"Width":	800,
		"Height":	600,
		"Title":	"View from 15th Floor",
		"Thumbnail":	{
			"Url":	"http:/*www.example.com/image/481989943",
```

### SQLite output on QNX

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

### Lua output on QNX

```
/data/onelua: (command line):1: unfinished string near <eof>
```

### LZ4 output on QNX

```
                                                                                |-Lorem ipsum       :  10000000 -> /-Lorem ipsum       :  10000000 ->   4658239 (2.147),  79.6 MB/s =-Lorem ipsum       :  10000000 ->   4658239 (2.147),  79.6 MB/s,  146.7 MB/s =-Lorem ipsum       :  10000000 -> \-Lorem ipsum       :  10000000 ->   4658239 (2.147), 120.0 MB/s |-Lorem ipsum       :  10000000 ->   4658239 (2.147), 120.0 MB/s,  146.7 MB/s |-Lorem ipsum       :  10000000 -> /-Lorem ipsum       :  10000000 ->   4658239 (2.147), 124.4 MB/s =-Lorem ipsum       :  10000000 ->   4658239 (2.147), 124.4 MB/s,  146.7 MB/s 1#
```
