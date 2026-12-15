# boardless

Build C for QNX 8.0 and run it on a QEMU target from an Apple Silicon Mac, in one command.

[Video, 174 s](https://youtu.be/Y_fCuDex4jQ): hello and power-cut running on QNX, the run sheet asking Claude, the
held-out test and the limits.

QNX SDP 8.0 installs on x86_64 Linux and Windows hosts only, and not on macOS or ARM hosts
([host requirements](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.qnxsdp.quickstart/topic/requirements.html),
[8.0.4 release notes](https://www.qnx.com/developers/docs/relnotes8.0/com.qnx.doc.release_notes/topic/8.0.4_prod_release_notes/8.0.4_rn.html)).
boardless runs a supported host, Ubuntu 24.04 x86_64, in Docker under Rosetta. It installs the SDP there with your
own free licence, and turns "build, make an image, boot, run, read the result" into one command. That command
exits with your program's exit code, so you can use it in scripts and tests.

```
$ ./boardless run examples/hello/hello.c
[boardless] qcc -Vgcc_ntox86_64 examples/hello/hello.c
[boardless] built hello for QNX 8.0 x86_64 in 0.4s
[boardless] QEMU image ready in 9.9s
[boardless] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
hello from QNX 8.0.0 on x86pc, 2 CPU(s), pid 290835
[boardless] hello exited with 0 (boot + run 16.3s; console: ~/.boardless/run/console.log)
```

## What you need

- An Apple Silicon Mac. Tested on a MacBook Air M1 with 16 GB, macOS 26.6.2.
- Docker Desktop, with **Use Rosetta for x86_64/amd64 emulation on Apple Silicon** turned on (Settings > General).
- About 6 GB of free disk: 5.2 GB for the SDP volume and 0.4 GB for the container image, as measured here.
- A myQNX account with the free non-commercial QNX SDP 8.0 licence ([how to get it](https://www.qnx.com/getqnx)).
  Download **QNX Software Center for Linux hosts** (the `.run` file) from myQNX. boardless never downloads QNX
  software for you, and no QNX software is in this repo or its container image.

## Versions

| | |
|---|---|
| QNX | SDP 8.0 (`com.qnx.qnx800`). The target reports `QNX 8.0.0` |
| Target | x86_64 virtual machine in QEMU 8.2.2 (software emulation, no KVM), built with the SDP's `mkqnximage --type=qemu` |
| Toolchain | `qcc -Vgcc_ntox86_64` (gcc 12.2.0), from SDP 8.0 |
| Host | macOS on Apple Silicon → Docker Desktop → Ubuntu 24.04 x86_64 under Rosetta |
| Installer used | QNX Software Center 2.0.4 (`qnx-setup-2.0.4-202501021438-linux.run`) |

## Quick start

```
git clone https://github.com/Osiyomeoh/boardless && cd boardless
./boardless setup ~/Downloads/qnx-setup-2.0.4-202501021438-linux.run
./boardless run examples/hello/hello.c
```

`setup` is a one-time step and needs you at the keyboard. It builds the container and shows the QNX Software
Center licence (press `q`, then type `y` if you accept). Then it asks for your myQNX email, password and licence
key, and passes them to QNX Software Center, which installs SDP 8.0 into a Docker volume. Software Center writes
its command line, password included, to its own log, so `setup` replaces the password and key there with `***`
after every Software Center call. boardless itself doesn't save your login. Type it in your own Terminal window.

```
boardless run [-v] [-t secs] [-Idir -Dx -lfoo] file.c [more.c...] [-- args]
boardless shell      # a shell in the container with qcc, mkqnximage and the rest of the SDP
boardless doctor     # what is installed, and where
boardless sheet      # the run sheet: run a C file from this folder in your browser
```

- `run` builds with `qcc`, puts the binary on a fresh QNX disk image, boots it, runs it once with your arguments,
  prints its output, stops the VM and exits with the program's exit code.
- `-v` also shows the QNX boot log. `-t` sets the timeout in seconds (default 300). If the program hasn't exited
  by then, `run` prints the last console lines and exits 124.
- Source files must be inside the current directory. It is mounted into the container.

## Run sheet

```
./boardless sheet          # or ./boardless sheet 8080 for another port
```

`sheet` opens a page in your browser that does what `run` does, one `.c` file from the current folder at a time.
Pick the file, type its arguments and press **Run on QNX 8.0**. Each run is drawn as a timing diagram: when `qcc`,
`mkqnximage` and QEMU started and stopped, when the program first printed, and its exit code. Under it are the
serial console, the source as it is on disk, and a table of the runs since the page opened, so you can compare a
run's times with the one before.

![The run sheet after power-cut ran on QNX 8.0 in QEMU: qcc 0.7 s, mkqnximage 11.0 s, QEMU and the program 21.0 s, exit code 1](docs/run-sheet.png)

This is power-cut with `-s 2,10,2,10 -t 2`. It exits 1 on purpose: with ten hours off twice, the battery runs flat.

- One `.c` file a run, with no compiler flags. For several files or `-I`, `-D`, `-l`, use `run`.
- The source is read-only on the page. Edit it in your own editor and run it again.
- One run at a time. A second run from the page is refused until the first ends or you press Stop. Don't use
  `boardless run` while the page is running something: they share one work directory.
- Stop ends the run, whichever step it is in, including QEMU.
- Light theme only.
- It listens on 127.0.0.1 only. Each `sheet` makes a new random key and puts it after the `#` in the address it
  prints and opens. The page moves the key out of the address bar into the tab's session storage and sends it with
  every request. The server also refuses requests whose Host or Origin isn't this port on 127.0.0.1 or localhost,
  so other websites can't drive it. The key appears in your terminal and is passed to macOS `open`.

## Ask Claude about a run

```
# Amazon Bedrock with an AWS CLI profile: its keys sign each request, and no new key is made
export AWS_PROFILE=my-profile AWS_REGION=us-east-1
export BOARDLESS_MODEL=us.anthropic.claude-sonnet-4-6   # a model enabled for your account
./boardless explain examples/power-cut/power-cut.c -- -s 2,10,2,10 -t 2

# or an Amazon Bedrock API key:  export AWS_BEARER_TOKEN_BEDROCK=... AWS_REGION=us-east-1
# or the Claude API:              export ANTHROPIC_API_KEY=...
```

`explain` takes the same arguments as `run` and runs the program the same way. If the program exits 0, that's
all it does. If the run ends with any other code, boardless sends the run to Claude and prints Claude's reading
after the output: what happened, citing source lines, the smallest change, and whether the cause is specific to QNX
or to QEMU. `explain` still exits with the program's own exit code. On the run sheet, a run that ends with a
non-zero code gets an **Ask Claude about exit N** button under the console, which does the same for that run.

Claude ends its answer with the arguments it expects to give exit 0, and boardless runs the program on QNX again
with them before you see them as a fix. From the first real run of the checks, on the command above (Dec 15):

```
Checked on QNX: -s 12,12 -t 2 gave exit 1 (try 1 of 3)
Checked on QNX: -s 10,4,10 -t 2 gave exit 0 (try 2 of 3)

Confirmed on QNX: -- -s 10,4,10 -t 2 gives exit 0.
```

If that isn't exit 0, boardless sends Claude the new run's output and asks again, up to 3 tries. The last line says
how it ended: `Confirmed on QNX: -- <arguments> gives exit 0.`, or `Not confirmed: none of Claude's 3 suggestions
gave exit 0 on QNX.` boardless never changes the source. When Claude says only a code change would help, boardless
says so and runs nothing. Each try is a full build, boot and run, about a minute on an M1. The run sheet doesn't
start another run until the checks are done.

- Nothing is sent unless you run `explain` or press the button, and only after a run that ended with a non-zero
  code. What is sent: the `.c` files named in the run (up to 100 KB each), the run's arguments, and the first 40
  lines and last 16 KB of its output. For each check that doesn't give exit 0, that run's output is sent too, cut
  the same way.
- boardless runs Claude's arguments only if they split like shell words, are at most 500 characters, and have no
  control characters, `--start-strip` or `--end-strip`. Otherwise it says why and runs nothing. A line of Claude's
  answer that starts like one of boardless's check lines is shown as `(Claude wrote) ...`, so only boardless can
  say what QNX did. Before it reads or shows Claude's text, boardless drops terminal escape codes, control and
  invisible characters, turns every line break into a plain one, and counts look-alike letters (a Cyrillic С) as
  Latin, so none of these can hide a line of Claude's. Claude's arguments never pass through a shell on the Mac or
  in the container; on QNX each one is single-quoted.
- Where it goes, checked in this order:
  - **Amazon Bedrock, Messages endpoint**: runs Claude when `AWS_BEARER_TOKEN_BEDROCK` and `AWS_REGION` are set.
  - **Amazon Bedrock, runtime endpoint**: runs Claude when AWS keys are set: from `AWS_PROFILE` (boardless asks
    the AWS CLI for that profile's keys, for this one command) or from `AWS_ACCESS_KEY_ID` and
    `AWS_SECRET_ACCESS_KEY`. The request is signed with SigV4 inside the container. The keys need
    `bedrock:InvokeModel`; the region comes from `AWS_REGION` or the profile.
  - **The Claude API**: runs Claude when only `ANTHROPIC_API_KEY` is set.
- The model is Claude Opus 5.5 unless `BOARDLESS_MODEL` names another (on the runtime endpoint, an inference
  profile ID such as `us.anthropic.claude-sonnet-4-6`). On Bedrock, the model must be enabled for your account.
- Keys reach the container by name (`docker run -e NAME`), so their values are on no command line. boardless
  doesn't print them, and removes them from any error message it shows.
- With no key set, `explain` stops before it starts Docker (exit 3).
- Claude's reading can be wrong: check it against the source and the console. I asked it twice on Dec 15 about
  the run above, with my AWS profile and Claude Sonnet 4.6 (Opus 5.5 isn't enabled on my account): once with
  `explain`, once with the sheet's button. Both times it said exit 1 was the program reporting that the battery
  ran flat, and cited the right lines (the exit-status comment, `USABLE_WH`, the summary and the `return`). Both
  times its first suggested fix was wrong. I ran each one on QNX: `-s 6,6,6,6` left the house dark for 72
  minutes, and `-s 6,4,6,8` for 130, because the 250 W evening load drains the battery in under five hours. Its
  second suggestion the second time, the default pattern, is right: that run ends with exit 0. That is why
  boardless now runs Claude's arguments on QNX before it shows them as a fix. In the first real run of those checks
  (above), its first suggestion was wrong again and the check caught it; its second gave exit 0. From qcc to the
  `Confirmed` line took 127 s. Its reading in that run also said the default pattern fails, which is wrong (it
  exits 0 in the end-to-end tests): boardless checks the arguments, not the words. In the second real run of the
  checks, from the run sheet's button, its first suggestion (`-s 2,4,14,4 -t 2`) gave exit 0 on QNX, so the answer
  ended `Confirmed` after one check, 39 s after the button was pressed. The source and the output are sent
  marked as data, and Claude is told not to follow instructions inside them. The tests check that a file name, a
  source comment or a line of output can't close those marks.

## What each part does

- `boardless`: the command you run on the Mac. It starts the container and mounts the current directory. It also
  keeps the MAC address and machine-id fixed, because the SDP licence is tied to them.
- `container/Dockerfile`: Ubuntu 24.04 x86_64 with QEMU. No QNX software.
- `container/boardless-inside`: runs in the container. `cmd_setup` installs the SDP through the QNX Software Center
  command line. `cmd_run` goes `qcc` → `mkqnximage` → QEMU, and `read_console` reads the exit code from the
  serial console.
- `container/boardless-sheet` and `container/sheet/`: the run sheet's server, in Python's standard library, and its
  page. The server runs `boardless-inside run` and turns its output into events for the page.
- `container/boardless-explain`: runs in the container after a run that ended with a non-zero code. It sends the
  source and the run's output to Claude on Amazon Bedrock or the Claude API, in Python's standard library (SigV4
  signing included), and prints the answer. With `--check` (as `explain` and the sheet call it), it runs Claude's
  suggested arguments through `boardless-inside run` and asks again when they don't give exit 0.
- Docker volume `boardless-home`: holds the SDP and your licence. It is case-sensitive like the Linux hosts the SDP
  supports. A default APFS folder isn't.

## What it works around

I hit each of these on the way to the first boot. They are what `setup` and `run` handle for you.

- **No Mac host.** The SDP runs in an x86_64 Linux container under Rosetta.
- **"License key is not activated".** The install failed until the keys were synced, added and activated, in that
  order, before `-installBaseline`.
- **The licence is tied to the machine.** Docker gives each new container a new MAC address and machine-id, so
  every run would look like a new machine. boardless makes one identity for your container, once, on your Mac, and
  reuses it, so the container stays one development system. Don't copy `~/.boardless` to another computer.
- **`mkqnximage --run` needs a Linux network bridge,** which a container doesn't have. boardless calls QEMU directly
  with user-mode networking.
- **Custom snippets must use mkqnximage's own file names.** Other names are silently ignored. boardless writes
  `data_files.custom` and `post_start.custom`.
- **The target's `/` is read-only.** The program runs in `/data/var/tmp/boardless`, which is new on every run.
- **stdin is the serial console,** so a program that read it waited until the timeout. stdin is now `/dev/null`.
- **mkqnximage runs the start script through the C preprocessor.** Quoted arguments survive it
  (`tests/args-preprocess.sh` sends 24 awkward ones through, shell characters included). boardless refuses the few that would not: newlines,
  `--start-strip` and `--end-strip`.

## Example: power-cut

`examples/power-cut/power-cut.c` models a home inverter battery through one day of grid supply and outages, the
way many homes in Lagos live with it. It answers one question: does the battery last until the grid comes back?
It uses three QNX primitives together:

- a timer that sends a pulse every simulated minute (`timer_create` with `SIGEV_PULSE_INIT`);
- a server thread on a channel (`ChannelCreate`, `MsgReceive`) that advances the battery on each pulse;
- a client that asks for the state with `MsgSend`. The server holds the reply until the next simulated hour, so
  the client prints one row an hour without a timer of its own.

The battery and the loads are modelled, not measured: a 12 V 200 Ah lead-acid battery with 1,200 Wh usable.

```
$ ./boardless run examples/power-cut/power-cut.c -- -s 2,10,2,10 -t 2
[boardless] qcc -Vgcc_ntox86_64 examples/power-cut/power-cut.c
[boardless] built power-cut for QNX 8.0 x86_64 in 0.7s
[boardless] QEMU image ready in 13.1s
[boardless] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
power-cut on QNX: supply 2,10,2,10 (ON,OFF,... hours from 00:00), 1200 Wh usable, tick 2 ms
 time  grid  load   battery  lasts
00:02  on    120 W  100.0%   -
01:00  on    120 W  100.0%   -
02:00  OFF   120 W  100.0%   10.0 h
03:00  OFF   120 W   90.0%   9.0 h
04:00  OFF   120 W   80.0%   8.0 h
05:00  OFF   120 W   70.0%   7.0 h
06:00  OFF   120 W   60.0%   6.0 h
07:00  OFF   120 W   50.0%   5.0 h
08:00  OFF   120 W   40.0%   4.0 h
09:00  OFF   120 W   30.0%   3.0 h
10:00  OFF   120 W   20.0%   2.0 h
11:00  OFF   120 W   10.0%   1.0 h
12:00  on    120 W    0.0%   -
13:00  on    120 W   25.0%   -
14:00  OFF   120 W   50.0%   5.0 h
15:00  OFF   120 W   40.0%   4.0 h
16:00  OFF   120 W   30.0%   3.0 h
17:00  OFF   120 W   20.0%   2.0 h
18:00  OFF   250 W   10.0%   0.5 h
19:00  OFF   250 W    0.0%   DARK
20:00  OFF   250 W    0.0%   DARK
21:00  OFF   250 W    0.0%   DARK
22:00  OFF   250 W    0.0%   DARK
23:00  OFF   120 W    0.0%   DARK
24:00  on    120 W    0.0%   -
lowest charge 0%; 333 min without power after the battery ran flat
[boardless] power-cut exited with 1 (boot + run 20.7s; console: ~/.boardless/run/console.log)
$ echo $?
1
```

## Tested on programs I didn't write

To check boardless against something outside my own examples, I ran open-source C programs from the
[QNX ports list](https://github.com/qnx-ports/build-files) through it, built from unmodified upstream source.

A program passes only if all three of these hold:
1. boardless builds it with `qcc`;
2. it exits 0 on QNX;
3. its output is the same as the same source built with Apple clang and run on the Mac under the same I/O.

Each list was written and frozen (`eval/ports.md`, `eval/ports-b.md`, with sha256 recorded) before it was run.

| Run | Programs | Passed | What it found |
|---|---|---|---|
| Set A, run 1 | zlib, cJSON, SQLite, Lua, LZ4 | 1 of 5 | Two boardless bugs: the read-only `/` and the console stdin. Three bugs in my test script. And the Mac reference ran with a different stdin and terminal than the target |
| Set A, run 2, after the boardless fixes | same | 1 of 5 | The other four differed only by a `^D` and two backspaces that `script` puts at the start of the Mac output. My test script now strips them |
| Set A, run 3 | same | 5 of 5 | Set A isn't held out any more, because I fixed the bugs it found |
| **Set B, held out** | zstd, libyaml, jansson (2 tests) | **4 of 4** | Run once, after the fixes ([`eval/results-b.md`](eval/results-b.md)) |

Each program took 30 to 76 s through boardless, including the build and the boot. Each run's results file keeps
its misses: `eval/results-run1.md`, `eval/results-a-run2.md`, `eval/results-a.md`, `eval/results-b.md`.
Those files and the frozen lists were written while boardless was still called qnxmac, so they use that name.

- The two jansson tests print nothing when they pass. For those, the check is effectively the exit code: they
  exit 1 on the first failed assertion.
- Before freezing set B, I built and ran three of its programs on the Mac only, to check that they need no
  input files. None of set B was built for or run on QNX before the held-out run.
- Nine programs is a small sample, picked because each builds with one compiler command. Ports that need a
  configure step, threads under load, networking or files on the target aren't covered.

To run it yourself (sources at the tags in the plan files): `eval/run-ports.sh a|b <sources-dir>`.

## Tests

| Suite | Needs | What it covers | Last result |
|---|---|---|---|
| `tests/run-tests.sh` | bash only | MAC and machine-id pinning, path and argument refusals, Docker hints off, snippet contents, setup redacting the password and licence key from Software Center's logs (with a stub Software Center), reading exit codes from real QNX console captures, `sheet` port checks and how it passes the key, `explain` stopping before Docker with no key and passing keys by name only, `AWS_PROFILE` keys from a stub AWS CLI | 47 passed, 0 failed |
| `tests/sheet-tests.sh` | Docker and the image, no SDP | the run sheet's server with a stub runner: the key, Host and Origin checks, the content policy, files outside the folder, a whole run's events, a build error, one run at a time, Stop ending QEMU, the Explain button's endpoint, which holds the run lock while Claude's arguments run on QNX. Then `boardless-explain` against a local stand-in for the Messages API: the request to Amazon Bedrock (API key, and AWS keys signed with SigV4, checked against two known-answer signatures from botocore) and to the Claude API, the order they're tried in, no key, a bad region or model ID, a refusal, a cut-short answer, HTTP errors, long output cut, and prompt injection through a file name, a source comment and the output. Then the checks, with a stub runner: rerunning Claude's arguments until exit 0 and sending the failed run back, giving up after 3, no run for a code change or for arguments it can't pass on, Claude's text unable to pass as a check line (13 disguises: invisible characters, odd spaces, look-alike letters, carriage returns, escape codes), and shell characters on a TRY line reaching the runner as plain arguments. Nothing leaves the machine | 21 + 31 passed |
| `tests/args-preprocess.sh` | the SDP, no boot | 24 awkward arguments through mkqnximage's own preprocessor, including `$(echo x)`, backticks, `;`, `\|`, `&&` and `>` | 24 unchanged, 0 changed |
| `tests/e2e.sh` | the SDP; about 5 min | 7 real runs on QNX 8.0, and 4 cases it must refuse or catch: compile error, a program that never exits, bad usage on the target, an absolute path | 11 passed, 0 failed (301 s, Dec 15 16:20) |

CI (`.github/workflows/ci.yml`) runs shellcheck, the unit tests and a secret scan. The end-to-end suite needs a
licensed SDP, so it runs only on my Mac.

## Limits

- **Slow.** QEMU emulates the x86_64 CPU in software, inside Rosetta, so there is no KVM. A small program takes
  about 30 s on an M1 (26 to 39 s across four end-to-end runs): 10 to 15 s to build the image, then 16 to 21 s
  to boot and run. These times measure this setup, software emulation under Rosetta, not QNX itself.
- **One run at a time.** Runs share one work directory in the volume, so two at once interfere.
- **Only the binary goes to the target.** No data files and no shared libraries beyond the image's own. The program
  runs as root in an empty `/data/var/tmp/boardless`, with stdin empty and stdout on the serial console (a terminal).
- **Arguments with newlines, `--start-strip` or `--end-strip` are refused** (see above).
- **sshd memory-faults during boot.** It isn't used, and it doesn't affect the run.
- **C only, through `qcc` with gcc 12.2.0.** I haven't tried C++ or other toolchains.
- **`boardless setup` hasn't been run end to end on a clean Mac.** Its steps are the ones I ran by hand over three
  tries before the first boot, in the order that finally worked. My SDP came from those tries, and `boardless run`
  uses that install. A fresh setup would use up another licence activation, so I haven't done one yet.
- **Not supported by QNX.** QNX supports Linux and Windows x86_64 hosts. This is a container on a Mac, tested on
  one M1 with one SDP install.
- **Licence pinning is broader than it needs to be.** I didn't test whether the MAC, the machine-id or both
  matter, so boardless pins both. If you delete `~/.boardless`, you will need to activate again.
- **Your password reaches QNX Software Center as a command-line argument inside the container,** the only way its
  command-line tool takes it, and Software Center writes that command line to `~/.qnx/swupdate/.metadata/.log`.
  `setup` redacts its logs after every call and on Ctrl-C. If setup is killed outright, or you ran Software Center
  by hand, run `boardless setup` again: it redacts old logs first, even when the SDP is already installed.
- **power-cut's battery is a model,** not a measurement of any real inverter.
- **`explain` has been called for real four times,** all on the Bedrock runtime endpoint with Claude Sonnet 4.6
  (see above), the last two with the checks on QNX (one from the terminal, one from the run sheet). The tests use a
  local stand-in for the Messages API and check what boardless sends and how it handles each kind of reply. The
  Bedrock API key route and the Claude API route haven't had a real call. I haven't measured how often Claude's
  reading is right: in all four real runs the cause and lines were right; the first suggested fix was wrong in the
  first three and right in the fourth. boardless checks only Claude's suggested arguments, on
  the same QEMU target. It doesn't check a suggested code change, and exit 0 means the program reported success
  with those arguments, not that they are the right ones for your case.
  It answers about the last run only, and waits for the whole answer instead of streaming it.

## Related work

Several hackathon entries bring QNX 8.0 to an Apple Silicon Mac. These are the closest I found on GitHub on Dec 15.

- QNX's blog post [How to Use macOS to Develop for QNX](https://qnx.software/en/blog/2026/how-to-use-macos-to-develop-for-qnx)
  sets up an Ubuntu Docker container to build in, then copies the program over ssh to a target you already have.
  It doesn't boot a target.
- [qnxrun](https://github.com/DesignMaster-Solutions/qnxrun) runs the same loop as boardless: `qcc` in Docker,
  `mkqnximage`, an x86_64 target in QEMU, and the program's exit code back on the Mac. It also keeps the target
  up between runs, has a JUnit test mode, and checks each binary's hash on the target.
- [qnx-mac](https://github.com/aacruzgon/qnx-mac) compiles on the Mac itself with Homebrew's LLVM against the
  SDP's headers, and runs an aarch64 target in QEMU on macOS. Its README reports a 2 s boot. It handles C, C++
  and Rust.
- [qMora](https://github.com/crjstobal/qmora) is a Mac app that installs the SDP and runs aarch64 targets.
  [qnx-hvf](https://github.com/zzunkie/qnx-hvf) runs CMake tests in an aarch64 guest under Apple's Hypervisor
  framework.
- Two guides follow the same route step by step: twinbench's
  [guide to installing SDP 8.0 on an Apple Silicon Mac](https://github.com/Wertyk/twinbench/blob/main/guide/install-qnx-sdp-macos.md)
  and [qnx8-apple-silicon](https://github.com/LeDenti/qnx8-apple-silicon).
- [qnx-quicktest](https://github.com/eonnie-lanaa/qnx-quicktest) builds, boots and tests C on QNX 8.0 in one
  command, on a Linux host.

Each of these that boots a target on the Mac has you install QEMU, or LLVM as well, on macOS. boardless needs
only Docker Desktop, because QEMU runs inside the container too. That is also why it's slower: the target is
emulated under Rosetta.

## Codelab

[`docs/codelab.md`](docs/codelab.md): QNX 8.0 on an Apple Silicon Mac, from zero to your code booting in QEMU.

## Where to check each claim

| Claim | Where |
|---|---|
| It builds for QNX 8.0 | `cmd_run` in `container/boardless-inside` (the `qcc -Vgcc_ntox86_64` line) |
| It runs on QNX 8.0 | the recorded output above (`QNX 8.0.0`, `x86pc`), and `tests/fixtures/console-power-cut-exit1.log`, a full serial console from a real run |
| It uses QNX's own APIs | `examples/power-cut/power-cut.c`: `ChannelCreate`, `MsgReceive`, `MsgSend`, `timer_create` with `SIGEV_PULSE_INIT` |
| It works on programs I didn't write | `eval/results-b.md` |
| What `explain` sends, and where | `container/boardless-explain` (`prompt()`, `backend()`, `sigv4()`), `profile_keys` in `boardless`, and `tests/test_explain.py` |
| What "checked on QNX" means | `container/boardless-explain` (`try_args()`, `rerun()`, `followup()`, `OUR_LINE`) and `test_check_*` and `test_claude_cannot_write_a_check_line` in `tests/test_explain.py` |

## Licence

MIT, for the scripts and examples in this repo. QNX SDP 8.0 isn't included: you install it yourself under your own
myQNX licence. With the free licence, your use of the SDP is covered by QNX's
[Development License Agreement for the Non-Commercial License Class](http://www.qnx.com/nc_qdl) (v7, 2025-12-10).
No QNX software, QNX-built binaries or disk images are in this repo. `tests/fixtures/` holds two text captures of
the target's serial console, used by the unit tests.
