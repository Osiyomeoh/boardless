# Results: set B, outside programs on QNX 8.0 through qnxmac

Run 2026-12-15 03:24 WAT on Apple M1, macOS 26.6.2. Plan and pass rule frozen before the run: `eval/ports-b.md`.
Reference: the same source built with Apple clang version 21.0.0 and run natively on the Mac, under the same I/O.

| Program | Builds with qcc | Exit on QNX (Mac) | Output matches Mac | Wall time | Result |
|---|---|---|---|---|---|
| zstd v1.6.0 | yes | 0 (0) | yes: `10000000 -> 3239077 (x3.087)` | 76s | **PASS** |
| libyaml 0.2.7 (test-reader) | yes | 0 (0) | yes, 294 lines | 39s | **PASS** |
| jansson v2.15.1 (test_unpack) | yes | 0 (0) | yes, 0 lines | 41s | **PASS** |
| jansson v2.15.1 (test_object) | yes | 0 (0) | yes, 0 lines | 42s | **PASS** |

**4 of 4 pass.**


## Output on QNX (first 12 non-empty lines each)

### zstd v1.6.0

```
 |-Lorem ipsum       :  10000000 -> 
 |-Lorem ipsum       :  10000000 ->   3239077 (x3.087),   26.5 MB/s 
 |-Lorem ipsum       :  10000000 ->   3239077 (x3.087),   26.5 MB/s,   74.0 MB/s
 /-Lorem ipsum       :  10000000 ->   3239077 (x3.087),   26.5 MB/s,   78.7 MB/s
 1#
```

### libyaml 0.2.7 (test-reader)

```
checking utf-8 sequences...
	a simple test:
		+ (no error)
	an empty line:
		+ (no error)
	u-0 is a control character:
		+ (reader error: control characters are not allowed: #0 at 0)
	u-80 is a control character:
		+ (reader error: control characters are not allowed: #80 at 0)
	u-800 is valid:
		+ (no error)
	u-10000 is valid:
```

### jansson v2.15.1 (test_unpack)

```
```

### jansson v2.15.1 (test_object)

```
```
