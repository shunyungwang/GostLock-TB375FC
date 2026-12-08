# Kernels that are known to be patched

> 中文版本：[UNSUPPORTED_KERNELS_ZH.md](UNSUPPORTED_KERNELS_ZH.md)

A kernel whose `uname -r` matches a profile is not automatically usable. Every
backend needs the vulnerable primitive of CVE-2026-43499: the pselect/futex
chain keeps a stale `rt_mutex_waiter` alive because `remove_waiter()` reads
`current` while unqueuing it. A kernel that no longer does that has the rtmutex
UAF fix, so no profile can make it work — the profile only supplies geometry
(symbol and struct offsets), not the bug.

Such kernels are listed here and must **not** be added to `index.conf`.
Without an entry the app keeps refusing them, which is the correct behaviour.

| Kernel release | Devices | Result |
|---|---|---|
| `6.1.172-android14-11-g1c369adfa332-ab16037590` | Lenovo Xiaoxin Pad Pro 12.7 (`TB375FC`), `TB373FU` international firmware after the system update | **Unsupported.** rtmutex UAF fix present: `remove_waiter()` no longer reads `current`. The extractor refuses this image with exit code `6`. |

## Evidence

Image under test: a 64 MiB `boot.img` (header v4, `kernel_size` 16,668,786
bytes) pulled from the updated device.

```
sha256  368ce817cc24fe3cc5f3a4f3dd1c2daa65b43eef20a7516cbdbb785f85ce5e4a
```

Reproduce with the extractor from this tree:

```sh
(cd tools/extract_rs && cargo build --release)
build/extract/release/lsprivilege-extract boot.img --analysis
```

The extractor declares `rust-version = "1.97.1"`; on an older stable toolchain
add `--ignore-rust-version` to the `cargo build` line.

Output of `--analysis` (exit code `0`; the vulnerability warning goes to stderr
and the run continues so the rest of the geometry can be reported):

```text
info: kallsyms layout pre-6.4 recovered (102911 symbols)
warning: analysis continues: kernel already fixed the vulnerability: remove_waiter()@0x102109c never reads current (no mrs sp_el0); rtmutex UAF fix is present
warning: _text=0xffffffc008000000 does not match the mtk DRAM-base mapping; kernel_phys_load left unset so the runtime derives it (pass --phys to override)
warning: waiter fits at the last usable word (shift=3); wake_state falls outside the copied fd_set and relies on the kernel zero-initialising it
== LSPrivilege kernel analysis ==
release                 6.1.172-android14-11-g1c369adfa332-ab16037590
kernel_major            6.1
kernel_family           STRUCT_OFFSETS_6_1 (verified Android family)
kernel_phys_load        unset (no xbl_config.img; pass --phys or let the runtime derive it)
rt_mutex_waiter         lock=0x38 pi_tree_entry=0x18 task=0x30 tree_entry=0x0 wake_state=0x40 ww_ctx=0x50 size=0x58
mm_struct size          0x3c0
primitive               unavailable: kernel already fixed the vulnerability: remove_waiter()@0x102109c never reads current (no mrs sp_el0); rtmutex UAF fix is present
pselect chain           derived shift=1 waiter=0x98 chain=__arm64_sys_pselect6->core_sys_select
path multicast_waiter   available (ip_mc_msfadd=absent ip_mc_source@0xffffffc008ea8380)
path select_stack       available (core_sys_select@0xffffffc0083bc850 futex_wait@0xffffffc0081a4a10)
path tcp_zerocopy       available (tcp_zerocopy_receive@0xffffffc008e68ec4)
---------------------------------
suggested route         select_stack (high)
reasons                 - pselect/futex waiter layout derived from the kernel
note                    a device gate with the fixed CPU pair still decides whether a route is supported
```

The three routes still report `available` because that line only means their
symbols resolve and the middleware's call sites are reachable. It does not mean
the race can corrupt anything: `primitive` is the gate, and here it is
`unavailable`.

`--format conf` on the same image stops before writing a profile:

```text
info: kallsyms layout pre-6.4 recovered (102911 symbols)
error: kernel already fixed the vulnerability: remove_waiter()@0x102109c never reads current (no mrs sp_el0); rtmutex UAF fix is present
```

Exit code `6`, no `--out` file is produced.

## Dead ends that were considered

- **Importing a neighbouring 6.1 profile** (`6.1.162-…`, `6.1.157-…`): the app
  matches `uname -r` exactly, and the struct layout of those kernels differs
  from this image, so the merge is rejected and the geometry would be wrong.
- **Hand-writing a profile with this image's geometry**: the offsets can be
  recovered, but the run would fail at the race — the target object is no longer
  left dangling. None of the T1–T8 items in the README can pass, so the profile
  would only remove the app's refusal and expose the device to an unconditional
  kernel-memory failure.
- **Falling back to another route**: all three middleware routes use the same
  primitive; they differ in how the stale waiter is produced, not in whether the
  fix applies.

## When to add a row here

Run `--analysis` on the image before writing any profile. If `primitive` says
`unavailable` and names a fix, add a row to the table above, link the evidence
output, and stop: there is nothing to register. If a later firmware restores a
working primitive, that kernel gets a profile per the
[porting guide](README.md); it then leaves this list.
