# QNX 8.0 on an Apple Silicon Mac: from zero to your code booting in QEMU

QNX SDP 8.0 installs on x86_64 Linux and Windows hosts. It doesn't install on macOS or on ARM hosts
([host requirements](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.qnxsdp.quickstart/topic/requirements.html)).
This codelab gets it working on an M-series Mac anyway. You run a supported Linux host in Docker under Rosetta,
install the SDP there with the free licence, build a C program with `qcc`, and boot it on a QNX 8.0 x86_64
target in QEMU. Then you read your program's output and exit code back on the Mac.

Every command here was run on a MacBook Air M1 (16 GB, macOS 26.6.2), and the output shown is from those runs.
QNX doesn't support this route; it's a way to learn and try QNX 8.0 on the laptop you have.

**You will learn**
- which Linux host to run, and how to run it on Apple Silicon;
- how to install SDP 8.0 from the command line, in the licence order that works;
- how to cross-compile for a QNX x86_64 target with `qcc`;
- how to put your program on a QNX image with `mkqnximage`, and start it at boot;
- how to boot that image in QEMU without a network bridge, and get the output and exit code back.

**Time:** steps 5 to 8 run in about 30 s on an M1. Before that, a new licence can take up to an hour to appear,
and the SDP install (3.6 GB) takes as long as your connection needs.

**Steps:** 1. Before you start · 2. An x86_64 Linux host on your Mac · 3. A fixed identity and a case-sensitive
home · 4. Install SDP 8.0 · 5. Build for QNX · 6. Put your program on a QNX image · 7. Boot it in QEMU ·
8. Read the exit code · 9. Do it in one command · 10. Next: QNX message passing · Troubleshooting

---

## 1. Before you start

You need:
- An Apple Silicon Mac with about 6 GB of free disk.
- Docker Desktop. In Settings > General, turn on **Use Rosetta for x86_64/amd64 emulation on Apple Silicon**.
- A myQNX account with the free non-commercial licence. Follow the steps at https://www.qnx.com/getqnx: create the
  account, accept the non-commercial licence terms while logged in, and deploy the licence to yourself in your
  myQNX dashboard. The licence can take up to an hour to appear
  ([QNX's guide](https://qnx.software/en/blog/2026/how-to-get-a-free-qnx-license)).
- From myQNX downloads, **QNX Software Center for Linux hosts**: the `.run` file, not the Windows one. This
  codelab used `qnx-setup-2.0.4-202501021438-linux.run`. Save it in `~/Downloads`.
- Your licence key, from the License Manager in your myQNX dashboard.

You type your myQNX login and key into your own Terminal. Nothing in this codelab stores them.

## 2. An x86_64 Linux host on your Mac

SDP 8.0.2 added Ubuntu 24.04 as a supported host
([8.0.2 release notes](https://www.qnx.com/developers/docs/relnotes8.0/com.qnx.doc.release_notes/topic/8.0.2_prod_release_notes/8.0.2_rn.html)).
Docker Desktop can run an x86_64 Ubuntu 24.04 container on an M-series Mac by translating it with Rosetta. Check
that it does:

```
$ docker run --rm --platform linux/amd64 ubuntu:24.04 bash -c 'uname -m; head -1 /etc/os-release'
x86_64
PRETTY_NAME="Ubuntu 24.04.5 LTS"
```

Now build a host image with what the SDP and QEMU need. Clone this repo and build its container:

```
git clone https://github.com/Osiyomeoh/boardless && cd boardless
docker build --platform linux/amd64 -t boardless:24.04 container/
```

`container/Dockerfile` is Ubuntu 24.04 with QEMU 8.2.2 and the libraries QNX Software Center's Java runtime
needs. It has a non-root user, `qnx`. There's no QNX software in it.

## 3. A fixed identity and a case-sensitive home

Two things about the container matter for the SDP.

**The licence is tied to the machine.** Activation is node-locked, so it records the host's identity. A new
container normally gets a new MAC address, and its `/etc/machine-id` comes from the image, so a rebuild can
change it. To the licence, either change can look like a new machine. Make both once, and pass the same ones to
every container:

```
mkdir -p ~/.boardless
printf '02:%s\n' "$(od -An -N5 -tx1 /dev/urandom | tr -s ' ' ':' | sed 's/^://; s/:$//')" > ~/.boardless/mac
od -An -N16 -tx1 /dev/urandom | tr -d ' \n' > ~/.boardless/machine-id; echo >> ~/.boardless/machine-id
```

`02:` makes it a locally administered address, so it can't clash with a real network card. I didn't test whether
the MAC, the machine-id or both matter, so pin both.

**Keep the SDP on a case-sensitive filesystem.** The SDP comes from Linux hosts, where `A` and `a` are different
files. On this install, three pairs of its files differ only in case. They are terminfo entries for old HP
terminals, such as `hp2621A` and `hp2621a`. A default APFS folder on a Mac isn't case-sensitive, so one file of
each pair would overwrite the other. Put the SDP in a Docker volume instead. Docker Desktop keeps volumes on an
ext4 disk inside its Linux VM:

```
docker volume create boardless-home
```

Start a shell in the host with the identity, the volume and your Downloads folder:

```
docker run -it --rm --platform linux/amd64 --hostname boardless \
  --mac-address "$(cat ~/.boardless/mac)" \
  -v ~/.boardless/machine-id:/etc/machine-id:ro \
  -v boardless-home:/home/qnx \
  -v ~/Downloads:/installer:ro \
  -v "$PWD:/src" \
  boardless:24.04
```

Steps 4 to 8 happen in this shell.

## 4. Install SDP 8.0

Unpack QNX Software Center. It shows its licence: press `q` at the end, then type `y` if you accept.

```
sh /installer/qnx-setup-2.0.4-202501021438-linux.run --nox11 -- --target ~/qnxinstall --disable-auto-start
cd ~/qnxinstall/qnxsoftwarecenter
```

`qnxsoftwarecenter_clt` is its command-line tool
([QNX docs](https://qnx.com/developers/docs/qsc/com.qnx.doc.qsc.user_guide/topic/commandline_qsc.html)).
Read your login into variables without echoing the password:

```
read -rp "myQNX email: " U; read -rsp "myQNX password: " P; echo
read -rsp "licence key: " K; echo
A=(-myqnx.user "$U" -myqnx.password "$P")
```

**Order matters.** These are the failures I got by doing it in a different order:

| What I did | What happened |
|---|---|
| Installed without activating | `-installBaseline` failed: "License key is not activated" |
| Ran `-activateAll` without syncing first | "No registered license keys", and `~/.qnx/license` stayed empty |

This is the order that worked:

```
./qnxsoftwarecenter_clt "${A[@]}" -syncLicenseKeys
./qnxsoftwarecenter_clt "${A[@]}" -addLicenseKey "$K"
./qnxsoftwarecenter_clt "${A[@]}" -activateAll
./qnxsoftwarecenter_clt "${A[@]}" -mirror
./qnxsoftwarecenter_clt "${A[@]}" -installBaseline com.qnx.qnx800 -destination ~/qnx800
unset U P K A
```

I ran these commands over three attempts on this Mac: `-mirror` in the first, and the other four in the third,
which installed the SDP. I haven't run them as one sequence on a clean volume.

If `-addLicenseKey` says the key is already there, carry on. The install puts SDP 8.0 in `~/qnx800`: 3.6 GB on
this Mac, and a licence file in `~/.qnx/license/`. All of it is on the volume, so it's still there the next time
you start a container.

The tool takes the password only as a command-line argument. Anything that can list processes in this container
while it runs can see it, so run this in your own Terminal, on your own Mac.

**Then take your password out of the tool's log.** QNX Software Center writes its whole command line to
`~/.qnx/swupdate/.metadata/.log`, password and licence key included. After my runs, mine was there in plain text.
Replace both with `***`, then check:

```
find ~/.qnx/swupdate -name '*.log' -exec sed -i -E 's/(-myqnx\.password|-addLicenseKey)([[:space:]]+)[^[:space:]]+/\1\2***/g' {} +
grep -rlE --include='*.log' -e '-myqnx\.password [^*]' ~/.qnx/swupdate
```

The `grep` should print nothing. The `sed` replaces the first word after each option, so a password with a space
in it would leave the rest behind. `boardless setup` does this for you after every Software Center call, and it
also replaces the password itself wherever it appears.

## 5. Build for QNX

Load the SDP environment, then build with `qcc`. `-Vgcc_ntox86_64` picks gcc for an x86_64 QNX target.

```
source ~/qnx800/qnxsdp-env.sh
mkdir -p ~/codelab && cd ~/codelab
cp /src/examples/hello/hello.c .
qcc -Vgcc_ntox86_64 -Wall -o hello hello.c
file hello
```

```
QNX_HOST=/home/qnx/qnx800/host/linux/x86_64
QNX_TARGET=/home/qnx/qnx800/target/qnx
MAKEFLAGS=-I/home/qnx/qnx800/target/qnx/usr/include
hello: ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked, interpreter /usr/lib/ldqnx-64.so.2, BuildID[md5/uuid]=89c8ac18e2a25887acc54c52cda12034, with debug_info, not stripped
```

`qcc` took 0.3 s. The interpreter, `ldqnx-64.so.2`, is QNX's dynamic linker, from
`~/qnx800/target/qnx/x86_64/usr/lib/`. So `./hello` won't run in this Linux container; it runs on the QNX target.

`hello.c` prints the OS name, release and machine from `uname()`. It also reads the CPU count from the QNX
system page (`_syspage_ptr->num_cpu`), which exists only on QNX, so this program can't build for macOS or Linux.

## 6. Put your program on a QNX image

`mkqnximage` is in the SDP. It builds a bootable QNX image: a boot file system (IFS) and a disk. You add your own
files and start-up commands with snippet files in `local/snippets/`, under fixed names. A file with any other name
is ignored without a warning. The names it reads are the files in `~/qnx800/host/common/mkqnximage/inputs/`.

```
mkdir -p local/snippets
echo "[uid=0 gid=0 perms=755] hello=$HOME/codelab/hello" > local/snippets/data_files.custom
cat > local/snippets/post_start.custom <<'EOF'
echo "@@start@@"
mkdir -p /data/var/tmp/codelab && cd /data/var/tmp/codelab
/data/hello </dev/null
echo "@@exit=$?@@"
EOF
mkqnximage --type=qemu --arch=x86_64 --ssh-ident=none --noprompt --graphics=no --clean
```

- `data_files.custom` puts `hello` on the disk as `/data/hello`, mode 755.
- `post_start.custom` runs at the end of boot.
  - The `cd` matters because the target's `/` is the read-only boot image, so a program that writes a file in
    its working directory fails there.
  - `</dev/null` matters because stdin would otherwise be the serial console. Nobody types into it, so a program
    that reads stdin waits forever.
  - The markers make the output easy to find in the boot log.
- `mkqnximage` runs `post_start.custom` through the C preprocessor. A line containing `--start-strip` deletes
  everything up to the next `--end-strip`. Arguments in single quotes otherwise come through unchanged.

```
Options changed
Generating output/build/mount_fs.sh
...
Generating output/build/qemu_options
Building disk
Generating system partition . . .
Generating data partition . . .
Generating ifs . . .
Building boot partition . . .
Building disk . . .
Target type: qemu
Architecture: x86_64
Security: no
...
```

It took about 10 s. The image is in `output/`: `ifs.bin` is the 10.9 MB boot image, and `disk-qemu` is a
157 MB raw disk. `disk-qemu.vmdk` is a short text file that points QEMU at that disk.

## 7. Boot it in QEMU

`mkqnximage --run` starts QEMU with a Linux network bridge, which a container doesn't have. Call QEMU yourself
instead, with user-mode networking, and send the serial console to a file:

```
rm -f console.log
qemu-system-x86_64 -smp 2 -cpu max -m 1G \
  -drive file=output/disk-qemu.vmdk,if=ide,id=drv0 -kernel output/ifs.bin \
  -netdev user,id=net0 -device virtio-net-pci,netdev=net0 \
  -object rng-random,filename=/dev/urandom,id=rng0 -device virtio-rng-pci,rng=rng0 \
  -display none -monitor none -serial file:console.log &
until grep -q '@@exit=' console.log 2>/dev/null; do sleep 1; done; kill %1
sed -n '/@@start@@/,/@@exit=/p' console.log
```

```
[1] 516
qemu-system-x86_64: terminating on signal 15 from pid 1 (bash)
@@start@@
hello from QNX 8.0.0 on x86pc, 2 CPU(s), pid 315411
@@exit=0@@
[1]+  Done                    qemu-system-x86_64 -smp 2 -cpu max -m 1G ...
```

The `[1]` lines are your shell's job control, and signal 15 is the `kill`. Everything between the markers is
your program's output.

The `rm` matters when you run this again. Without it, the loop can find the last run's marker before QEMU
starts writing, and you see the old output.

There's no KVM on a Mac, so QEMU emulates the CPU in software, inside Rosetta. That is why the boot takes
about 16 s here. `-cpu max` gives the guest every CPU feature QEMU can emulate.

QNX's sshd fails during this boot with a memory fault. Nothing here uses it.

## 8. Read the exit code

The last marker carries your program's exit code. In a script:

```
code=$(sed -n 's/.*@@exit=\([0-9]*\)@@.*/\1/p' console.log | tr -d '\r')
echo "hello exited with $code"
```

```
hello exited with 0
```

Try it with a program that fails. Change `return 0;` in `~/codelab/hello.c` to `return 3;`:

```
sed -i 's/return 0;/return 3;/' hello.c
```

Then rerun the `qcc` line from step 5, the `mkqnximage` line from step 6, and steps 7 and 8. Skip step 5's
`cp`, which would copy the original back.

```
...
@@start@@
hello from QNX 8.0.0 on x86pc, 2 CPU(s), pid 303123
@@exit=3@@
...
hello exited with 3
```

## 9. Do it in one command

`boardless`, in this repo, does steps 3 to 8 for you. It also reads the console as QEMU writes it and stops the VM
as soon as the exit marker appears. Leave the container (`exit`), and on the Mac run:

```
./boardless run examples/hello/hello.c
echo $?
```

```
[boardless] qcc -Vgcc_ntox86_64 examples/hello/hello.c
[boardless] built hello for QNX 8.0 x86_64 in 0.4s
[boardless] QEMU image ready in 9.9s
[boardless] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)
hello from QNX 8.0.0 on x86pc, 2 CPU(s), pid 290835
[boardless] hello exited with 0 (boot + run 16.3s; console: ~/.boardless/run/console.log)
0

```

Run `./boardless setup <installer.run>` first if you skipped steps 3 and 4. It uses the same volume and
identity files as this codelab.

To watch where the time goes, run `./boardless sheet` instead. It opens a page on 127.0.0.1 where you pick a `.c`
file, type its arguments and run it. Each run is drawn as a timing diagram with one lane each for `qcc`
(step 5), `mkqnximage` (step 6) and QEMU (steps 7 and 8), next to the serial console and the exit code.

If a run ends with a code you didn't expect, `./boardless explain` runs it the same way and, when the code isn't
0, sends the source and the console to Claude and prints what it reads there: what happened, citing lines, and the
smallest change. It needs your own Amazon Bedrock key (`AWS_BEARER_TOKEN_BEDROCK` and `AWS_REGION`) or Claude API
key (`ANTHROPIC_API_KEY`) exported in your terminal; the README says exactly what is sent. On the run sheet, the
same thing is the **Ask Claude about exit N** button under the console.

## 10. Next: QNX message passing

`examples/power-cut/power-cut.c` models a home inverter battery through a day of grid supply and outages. It uses
the pieces that make QNX QNX. A server thread waits on a channel, and a timer sends it a pulse every simulated
minute:

```c
chid = ChannelCreate(0);
int self = ConnectAttach(0, 0, chid, _NTO_SIDE_CHANNEL, 0);
struct sigevent ev;
SIGEV_PULSE_INIT(&ev, self, SIGEV_PULSE_PRIO_INHERIT, PULSE_TICK, 0);
timer_create(CLOCK_MONOTONIC, &ev, &tid);
```

A client thread asks for the battery state with `MsgSend`, which blocks until the server replies. The server
saves the client's receive ID and replies only when the simulated hour turns. The client prints one row an hour
without a timer of its own:

```c
rcvid_t rcvid = MsgReceive(chid, &in, sizeof in, NULL);
if (rcvid > 0) { waiting = rcvid; continue; }      /* a query: hold the reply */
/* rcvid == 0: a timer pulse. Advance the battery one minute. On the hour: */
MsgReply(waiting, EOK, &st, sizeof st);
```

(Simplified from the file, which also answers the very first query at once.) Run it with 4 hours of supply a day:

```
./boardless run examples/power-cut/power-cut.c -- -s 2,10,2,10 -t 2
```

```
...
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

```

It exits 1 because the battery ran flat. `-s` gives alternating ON and OFF hours from midnight, and `-t` gives the
real milliseconds per simulated minute.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| `uname -m` prints `aarch64` | Docker isn't using an x86_64 image | Add `--platform linux/amd64`; turn on Rosetta in Docker Desktop |
| "License key is not activated" | Installed before activating | Run the step 4 commands in order |
| "No registered license keys" | Activated before syncing | `-syncLicenseKeys` first |
| The licence worked yesterday and fails today | New container, new identity | Pass the same `--mac-address` and `/etc/machine-id` every time (step 3) |
| Your program never runs; the boot log has no markers | Snippet file name is wrong | Use `post_start.custom` and `data_files.custom` exactly |
| Program fails writing a file | `/` is read-only on the target | `cd` to a directory under `/data` first |
| Boot finishes, then nothing until you kill QEMU | Program is reading stdin | Run it with `</dev/null` |
| Part of your start script is missing | `--start-strip` in it | Don't put `--start-strip` or `--end-strip` in `post_start.custom` |
