[中文](device-test-environment_ZH.md) | English

# Device test environment: TB375FC with TB373FU firmware

This fork targets one device state: a Lenovo Xiaoxin Pad Pro 12.7 (`TB375FC`) cross-flashed with the
`TB373FU` international firmware, rooted with KernelSU v3.3.1, with Shizuku-Next v14.0.42 as the
shell entry point. This page records that rig so a gate run on it can be reproduced and attributed.

The environment is a premise, not evidence. A run counts only as a gate record
(`docs/analysis/device-gates/`, template in [`documentation-standards.md`](documentation-standards.md)).

## Environment

| Item | Value |
|---|---|
| Device | Lenovo Xiaoxin Pad Pro 12.7, model `TB375FC` |
| Firmware | `TB373FU` international image already flashed on `TB375FC` hardware. The cross-flash was done outside this repository; it is not part of the app, the build, or the profile. |
| Kernel release | `6.1.138-android14-11-g151cf2b6bfbe-ab13719792` from `uname -r`; KMI `android14-6.1` |
| Kernel profile | `app/src/main/assets/kernel_profiles/6.1.138-android14-11-g151cf2b6bfbe-ab13719792.conf`: `recommend_shizuku = 0`, route `tcp_zerocopy` with `compact_waiter = 1`, `fallback.to = "select_stack"` |
| Root manager | KernelSU v3.3.1; LKM artifact `lkm-aarch64-android14-6.1_kernelsu.ko` |
| Shell entry | Shizuku-Next v14.0.42 (`v14.0.42-next`); package `moe.shizuku.privileged.api` |
| App under test | `LSPrivilege-v1.2(<commit count>)-arm64-v8a-debug.apk` from `./gradlew :app:assembleDebug` |
| Host | `adb` (platform-tools 36), JDK 21, Android NDK for the native build, Rust 1.97.1 for the extractor |

The app requires an exact `uname -r` match. A `TB373FU` OTA that moves the kernel release needs its
own profile; this environment does not cover it.

## 1. Kernel side: KernelSU v3.3.1

Since KernelSU v3.0 there is no ready-to-flash `boot.img`; LKM mode patches the stock image instead
(<https://kernelsu.org/guide/installation.html>).

1. Take `init_boot.img`, or `boot.img` when the firmware has no separate `init_boot` partition, from
   the **TB373FU** package that matches the installed build. Choose the partition from the flashed
   firmware's layout, not from the installed Android version.
2. Install the KernelSU v3.3.1 manager. Use **Select a file** with that image, then flash the patched
   image to the same partition. **Direct install** does the same when a root shell is already
   available.
3. Boot and confirm the manager reports an installed, working root.

Verification:

```sh
adb shell uname -r
# 6.1.138-android14-11-g151cf2b6bfbe-ab13719792
```

Any other string stops the run: the profile will not match and the app refuses to execute.

## 2. Shell entry: Shizuku-Next v14.0.42

1. Uninstall the official Shizuku, or thedjchi's fork, first. Shizuku-Next is signed with a different
   key and cannot replace it. A server started by the previous app can stay alive until it is
   stopped or the device reboots.
2. Install `shizuku-v14.0.42-next.apk` from the Shizuku-Next releases.
3. Start the server from the app, using USB debugging with a PC attached.
4. Open LSPrivilege, turn on **Run via Shizuku**, and grant access on the request.

Start the server through ADB, not through Shizuku-Next's root mode or start-on-boot, for a gate run.
A root-started server already holds uid 0, so LSPrivilege's Shizuku path would no longer exercise the
shell entry, and the run cannot be attributed to the route. Shizuku-Next documents that privileges
depend on the start method; record the server UID with the result.

`recommend_shizuku = 0` in this profile, so the app does not enable the toggle on its own. Enabling it
skips the W3 seccomp bypass stage, because the shell that Shizuku provides is not seccomp-filtered.

## 3. App and profile

```sh
./gradlew :app:assembleDebug            # JDK 21; output under build/app/outputs/apk/debug/
adb install -r "build/app/outputs/apk/debug/LSPrivilege-v1.2(<commit count>)-arm64-v8a-debug.apk"
```

Open the app and confirm the kernel card shows the release above and selects the built-in profile.
`./gradlew exportKernelProfiles` writes PRIV1 `.bin` files to `build/kernel-profiles/` when the
command-line path in [`README.md`](../../README.md) is used instead of the UI.

## 4. Gate run

Required preconditions, from [`AGENTS.md`](../../AGENTS.md): cold device, single route, clean boot
with KernelSU not loading a module, Shizuku started through ADB.

1. Power off and boot. Do not open the root manager's module screen.
2. Run the attack once from the app.
3. Read the newest `Download/lsprivilege-debug-log/<time>/` directory on the device. It contains
   `*.log.txt` plus the `profile.conf` and `profile.bin` that were actually used.
4. Pass criteria: `route_done status=0 clean=1/1`, `child is root!`, `exploit complete`, handoff
   `KernelSU ready`, and no kernel panic. Repeat the run and record the run count.
5. Archive the record as `docs/analysis/device-gates/<id>.md` following the gate template, and keep
   the log files it names. Earlier records are in git history:
   `git show 064cd1e5^:docs/analysis/device-gates/`.

`KERNEL-PANIC-01` applies here: the same build can pass, panic, and pass again. A panic is attributed
to code only after reproducing it on the same build and again on a cold device.

## 5. Probe

`tools/device-gate/probe-env.sh` reads the same fields from a connected device and exits non-zero when
they do not match this table. It is a preflight, not a gate.

```sh
bash tools/device-gate/probe-env.sh
bash tools/device-gate/probe-env.sh --release <uname -r> --loose   # other kernel, report only
```
