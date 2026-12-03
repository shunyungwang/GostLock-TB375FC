[English](device-test-environment.md) | 简体中文

# 设备测试环境：TB375FC 刷 TB373FU 固件

本分支只面向一种设备状态：Lenovo Xiaoxin Pad Pro 12.7（`TB375FC`）刷入 `TB373FU` 国际版固件，
以 KernelSU v3.3.1 取得 root，并用 Shizuku-Next v14.0.42 作为 shell 入口。本页记录这套环境，
使在它上面跑出的门禁结果可复现、可归因。

环境是前提，不是证据。只有归档成门禁记录（`docs/analysis/device-gates/`，模板见
[`documentation-standards_ZH.md`](documentation-standards_ZH.md)）的运行才算数。

## 环境

| 项目 | 取值 |
|---|---|
| 设备 | Lenovo Xiaoxin Pad Pro 12.7，型号 `TB375FC` |
| 固件 | `TB373FU` 国际版镜像已刷入 `TB375FC` 硬件。刷机在本仓库之外完成，不属于 App、构建或 profile。 |
| 内核版本 | `uname -r` 输出 `6.1.138-android14-11-g151cf2b6bfbe-ab13719792`；KMI `android14-6.1` |
| 内核 profile | `app/src/main/assets/kernel_profiles/6.1.138-android14-11-g151cf2b6bfbe-ab13719792.conf`：`recommend_shizuku = 0`，route `tcp_zerocopy` 的 `compact_waiter = 1`，`fallback.to = "select_stack"` |
| Root 管理器 | KernelSU v3.3.1；LKM 产物 `lkm-aarch64-android14-6.1_kernelsu.ko` |
| Shell 入口 | Shizuku-Next v14.0.42（`v14.0.42-next`）；包名 `moe.shizuku.privileged.api` |
| 被测 App | `./gradlew :app:assembleDebug` 产出的 `LSPrivilege-v1.2(<提交数>)-arm64-v8a-debug.apk` |
| 主机 | `adb`（platform-tools 36）、JDK 21、native 构建用的 Android NDK、提取器用的 Rust 1.97.1 |

App 要求精确匹配 `uname -r`。`TB373FU` 的 OTA 若更换了内核版本，需要单独的 profile，本环境不覆盖。

## 1. 内核侧：KernelSU v3.3.1

KernelSU v3.0 起不再提供可直接刷写的 `boot.img`，改用 LKM 模式修补官方镜像
（<https://kernelsu.org/guide/installation.html>）。

1. 从与当前系统版本对应的 **TB373FU** 包中取出 `init_boot.img`；若该固件没有独立的 `init_boot`
   分区，则取 `boot.img`。分区选择看已刷固件的布局，不看当前运行的 Android 版本。
2. 安装 KernelSU v3.3.1 管理器，用 **选择文件** 选中该镜像，再把修补结果刷回同一分区。已有 root
   shell 时，**直接安装** 做的是同一件事。
3. 重启，确认管理器显示已安装且 root 可用。

核对：

```sh
adb shell uname -r
# 6.1.138-android14-11-g151cf2b6bfbe-ab13719792
```

输出其他字符串就停止：profile 不会匹配，App 会拒绝执行。

## 2. Shell 入口：Shizuku-Next v14.0.42

1. 先卸载官方 Shizuku 或 thedjchi 的分支。Shizuku-Next 使用不同签名，无法覆盖安装；旧 App 启动的
   server 可能仍在运行，直到被停止或设备重启。
2. 安装 Shizuku-Next releases 中的 `shizuku-v14.0.42-next.apk`。
3. 在 App 内以 USB 调试方式启动 server，电脑保持连接。
4. 打开 LSPrivilege，开启 **通过 Shizuku 执行**，在弹出的请求中授权。

门禁运行请用 ADB 启动 server，不要用 Shizuku-Next 的 root 模式或开机自启。root 启动的 server 本身已是
uid 0，LSPrivilege 的 Shizuku 路径不再走 shell 入口，结果无法归因到 route。Shizuku-Next 明确说明
权限取决于启动方式，请把 server UID 一并记录。

该 profile 的 `recommend_shizuku = 0`，App 不会自动打开该开关。打开后会跳过 W3 seccomp bypass 阶段，
因为 Shizuku 提供的 shell 没有 seccomp 过滤。

## 3. App 与 profile

```sh
./gradlew :app:assembleDebug            # JDK 21；产物在 build/app/outputs/apk/debug/
adb install -r "build/app/outputs/apk/debug/LSPrivilege-v1.2(<提交数>)-arm64-v8a-debug.apk"
```

打开 App，确认内核卡片显示上面的版本，且选中的是内置 profile。改用命令行入口时，
`./gradlew exportKernelProfiles` 会把 PRIV1 `.bin` 写到 `build/kernel-profiles/`，用法见
[`README_ZH.md`](../../README_ZH.md)。

## 4. 门禁运行

[`AGENTS.md`](../../AGENTS.md) 要求的前提：冷机、单 route、干净启动且 KernelSU 未加载模块、
Shizuku 经 ADB 启动。

1. 关机后重新开机，不要打开 root 管理器的模块页面。
2. 在 App 中执行一次攻击。
3. 查看设备上最新的 `Download/lsprivilege-debug-log/<时间>/` 目录，其中有 `*.log.txt`，以及本次实际
   生效的 `profile.conf` 与送入 native 的 `profile.bin`。
4. 通过判据：`route_done status=0 clean=1/1`、`child is root!`、`exploit complete`、handoff
   `KernelSU ready`，且无 kernel panic。重复运行并记录次数。
5. 按门禁模板把记录归档为 `docs/analysis/device-gates/<编号>.md`，并保留记录中列出的日志文件。
   历史记录见 `git show 064cd1e5^:docs/analysis/device-gates/`。

`KERNEL-PANIC-01` 在此适用：同一构建可能通过、panic、再次通过。只有同构建复现并在冷机上复跑，
才能把 panic 归因到代码。

## 5. 环境探针

`tools/device-gate/probe-env.sh` 从已连接的设备读取上表字段，不匹配时以非零退出。它是预检，不是门禁。

```sh
bash tools/device-gate/probe-env.sh
bash tools/device-gate/probe-env.sh --release <uname -r> --loose   # 其他内核，仅报告
```
