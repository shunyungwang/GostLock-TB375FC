# LSPrivilege

[中文](README_ZH.md)

LSPrivilege is a modular Android kernel privilege-escalation app for gaining temporary root on supported kernels and loading root managers such as KernelSU or APatch. It is designed to support multiple exploit backends rather than targeting a single vulnerability (currently shipping CVE-2026-43499, with additional backends planned).

> **Not supported on the latest firmware.** The newest kernel this device receives,
> `6.1.172-android14-11-g1c369adfa332-ab16037590`, already carries the rtmutex UAF fix, so this
> method does not work on it and no profile can change that. The fork supports the kernel described
> under [test environment](#test-environment-and-test-items) below; the analysis output and the
> list of patched kernels are in
> [kernels known to be patched](docs/kernel_profiles/UNSUPPORTED_KERNELS.md).

## Use the app

1. Install a root manager APK from [KernelSU](https://github.com/tiann/KernelSU), [SukiSU Ultra](https://github.com/SukiSU-Ultra/SukiSU-Ultra), [BakaSU/ReSukiSU](https://github.com/Baka-SU/BakaSU), [KowSU](https://github.com/KOWX712/KernelSU), or [APatch](https://github.com/bmax121/APatch).
2. Install the LSPrivilege APK and open it.
3. Check that your kernel is supported, then tap **Run**.

Support requires an exact `uname -r` match. Check the [supported devices](docs/kernel_profiles/SUPPORTED_DEVICES.md) for your kernel build.

If Shizuku is enabled, start it with ADB before running LSPrivilege. Tap LSPrivilege's status card to grant access.

Any root manager that ships `libksud.so` or `libapd.so` provides `ksud`/`apd` for module loading. The built-in list (KernelSU, SukiSU Ultra, ReSukiSU, BakaSU, KowSU, APatch) is auto-detected, and other managers can be picked in **Settings → Root manager**. Without `ksud`/`apd`, W1/W2 still grant uid 0 but no module is loaded.

## Test environment and test items

This fork is developed and gated on one rig: a Lenovo Xiaoxin Pad Pro 12.7 (`TB375FC`) cross-flashed
with `TB373FU` international firmware, rooted with KernelSU v3.3.1 in LKM mode, with Shizuku-Next
v14.0.42 (`moe.shizuku.privileged.api`) as the shell entry. The built-in profile
`6.1.138-android14-11-g151cf2b6bfbe-ab13719792` covers exactly that kernel.

> **This rig is currently on an unsupported kernel.** A system update moved the device to
> `6.1.172-android14-11-g1c369adfa332-ab16037590`, which ships the rtmutex UAF fix
> (`remove_waiter()` no longer reads `current`). No profile can restore the missing primitive,
> and the extractor refuses that image with exit code `6`, so this fork does not support it. The
> items below describe the last supported kernel; the analysis output is archived in
> [kernels known to be patched](docs/kernel_profiles/UNSUPPORTED_KERNELS.md).

| # | Test item | How | Passes when |
|---|---|---|---|
| T1 | Kernel release matches | `adb shell uname -r` | prints `6.1.138-android14-11-g151cf2b6bfbe-ab13719792` |
| T2 | Built-in profile is selected | Kernel card in the app, or the environment probe | the card shows that release and `index.conf` lists it |
| T3 | Environment preflight | `bash tools/device-gate/probe-env.sh` | 0 mismatches, exit code 0 |
| T4 | Shizuku shell entry | Start Shizuku-Next through ADB, grant access, enable **Run via Shizuku** | the server runs as shell, and the log skips W3 |
| T5 | Route hit and write verification | One cold-device run with a single route | `route_done status=0 clean=1/1` |
| T6 | uid 0 handoff | The same run | `child is root!`, `exploit complete`, `KernelSU ready` |
| T7 | Stability | Repeat the run on a cold device and record the count | no kernel panic; a panic follows `KERNEL-PANIC-01` |
| T8 | Evidence | Read `Download/lsprivilege-debug-log/<time>/` | `*.log.txt` plus the `profile.conf` and `profile.bin` that were used |

Start the Shizuku server through ADB, not in its root mode or on boot: a root-started server already
holds uid 0, and the run can no longer be attributed to the route.

No device gate record exists for this rig yet. A run counts only when archived in the
`docs/analysis/device-gates/` format. Setup details are in the
[device test environment](docs/development/device-test-environment.md).

The debug APK for this rig is attached to the [v1.2-tb375fc release](https://github.com/shunyungwang/GostLock-TB375FC/releases/tag/v1.2-tb375fc).

## Add a kernel profile

You can import a profile without rebuilding the app:

- **Parse OTA link** accepts a full OTA ZIP URL.
- **Parse local image** accepts `boot.img` and an optional `xbl_config.img`.
- **Import offsets.conf (v2)** accepts a HOCON profile. **Import offsets.json (v1)** converts an older JSON report in the app.

Extractor output is an unverified candidate. The app checks missing or invalid fields before execution. Generating a profile does not prove device support. See the [porting guide](docs/kernel_profiles/README.md) for validation and built-in registration.

See the [MediaTek guide](docs/kernel_profiles/MEDIATEK.md) for image-based address recovery and the rooted-device fallback.

## Command-line tools

<details>
<summary>Run the native binary with an exported profile</summary>

Requires the Android NDK, `make`, Gradle, and ADB. An adb shell run skips the app's seccomp bypass stage.

```sh
make -C src lsprivilege
./gradlew exportKernelProfiles
adb push build/native/lsprivilege /data/local/tmp/lsprivilege
adb push "build/kernel-profiles/<release>.bin" /data/local/tmp/profile.bin
adb shell chmod 755 /data/local/tmp/lsprivilege
adb shell /data/local/tmp/lsprivilege --load-prebuilt-profile /data/local/tmp/profile.bin
```

</details>

<details>
<summary>Build and run the offset extractor</summary>

Requires Rust. The extractor accepts a boot image, a full OTA ZIP, or an HTTP(S) URL.

```sh
(cd tools/extract_rs && cargo build --release)
build/extract/release/lsprivilege-extract boot.img --xbl-config xbl_config.img --format conf --out profile.conf
build/extract/release/lsprivilege-extract OTA.zip --format conf --out profile.conf
```

Import `profile.conf` in the app. Omit `--xbl-config` if you do not have that image. The extractor rejects a patched `remove_waiter()` with exit code `6`.

</details>

## Reference

- [Profile schema](docs/kernel_profiles/PROFILE_SCHEMA.md) and [execution defaults](docs/kernel_profiles/defaults.md)
- [Device test environment: TB375FC with TB373FU firmware](docs/development/device-test-environment.md)
- [Native core](src/core/README.md)
- [Add a component](docs/development/adding-a-component.md), [engineering rules](docs/development/engineering-standards.md), and [writing rules](docs/development/documentation-standards.md)

## Credits and license

Licensed under [Apache License 2.0](LICENSE). Based on:

- [NebuSec/CyberMeowfia](https://github.com/NebuSec/CyberMeowfia)
- [JoinChang/ghostlock-oneplus](https://github.com/JoinChang/ghostlock-oneplus)
- [x-spy/CVE-2026-43499-popsicle](https://github.com/x-spy/CVE-2026-43499-popsicle)
