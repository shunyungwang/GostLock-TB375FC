[English](device-test-environment.md) | 繁體中文

# 裝置測試環境：TB375FC 刷 TB373FU 韌體

本分支只面向一種裝置狀態：Lenovo Xiaoxin Pad Pro 12.7（`TB375FC`）刷入 `TB373FU` 國際版韌體，
以 KernelSU v3.3.1 取得 root，並用 Shizuku-Next v14.0.42 作為 shell 入口。本頁記錄這套環境，
使在它上面跑出的門禁結果可重現、可歸因。

環境是前提，不是證據。只有歸檔成門禁記錄（`docs/analysis/device-gates/`，模板見
[`documentation-standards_ZH.md`](documentation-standards_ZH.md)）的執行才算數。

## 環境

| 項目 | 取值 |
|---|---|
| 裝置 | Lenovo Xiaoxin Pad Pro 12.7，型號 `TB375FC` |
| 韌體 | `TB373FU` 國際版映像已刷入 `TB375FC` 硬體。刷機在本倉庫之外完成，不屬於 App、建置或 profile。 |
| 內核版本 | `uname -r` 輸出 `6.1.138-android14-11-g151cf2b6bfbe-ab13719792`；KMI `android14-6.1` |
| 內核 profile | `app/src/main/assets/kernel_profiles/6.1.138-android14-11-g151cf2b6bfbe-ab13719792.conf`：`recommend_shizuku = 0`，route `tcp_zerocopy` 的 `compact_waiter = 1`，`fallback.to = "select_stack"` |
| Root 管理器 | KernelSU v3.3.1；LKM 產物 `lkm-aarch64-android14-6.1_kernelsu.ko` |
| Shell 入口 | Shizuku-Next v14.0.42（`v14.0.42-next`）；套件名稱 `moe.shizuku.privileged.api` |
| 被測 App | `./gradlew :app:assembleDebug` 產出的 `LSPrivilege-v1.2(<提交數>)-arm64-v8a-debug.apk` |
| 主機 | `adb`（platform-tools 36）、JDK 21、native 建置用的 Android NDK、提取器用的 Rust 1.97.1 |

App 要求精確匹配 `uname -r`。`TB373FU` 的 OTA 若更換了內核版本，需要單獨的 profile，本環境不涵蓋。

## 1. 內核側：KernelSU v3.3.1

KernelSU v3.0 起不再提供可直接刷寫的 `boot.img`，改用 LKM 模式修補官方映像
（<https://kernelsu.org/guide/installation.html>）。

1. 從與目前系統版本對應的 **TB373FU** 套件中取出 `init_boot.img`；若該韌體沒有獨立的 `init_boot`
   分區，則取 `boot.img`。分區選擇看已刷韌體的佈局，不看目前執行的 Android 版本。
2. 安裝 KernelSU v3.3.1 管理器，用 **選擇檔案** 選中該映像，再把修補結果刷回同一分區。已有 root
   shell 時，**直接安裝** 做的是同一件事。
3. 重新開機，確認管理器顯示已安裝且 root 可用。

核對：

```sh
adb shell uname -r
# 6.1.138-android14-11-g151cf2b6bfbe-ab13719792
```

輸出其他字串就停止：profile 不會匹配，App 會拒絕執行。

## 2. Shell 入口：Shizuku-Next v14.0.42

1. 先解除安裝官方 Shizuku 或 thedjchi 的分支。Shizuku-Next 使用不同簽章，無法覆蓋安裝；舊 App 啟動的
   server 可能仍在執行，直到被停止或裝置重新開機。
2. 安裝 Shizuku-Next releases 中的 `shizuku-v14.0.42-next.apk`。
3. 在 App 內以 USB 偵錯方式啟動 server，電腦保持連線。
4. 開啟 LSPrivilege，啟用 **透過 Shizuku 執行**，在跳出的請求中授權。

門禁執行請用 ADB 啟動 server，不要用 Shizuku-Next 的 root 模式或開機自啟。root 啟動的 server 本身已是
uid 0，LSPrivilege 的 Shizuku 路徑不再走 shell 入口，結果無法歸因到 route。Shizuku-Next 明確說明
權限取決於啟動方式，請把 server UID 一併記錄。

該 profile 的 `recommend_shizuku = 0`，App 不會自動啟用該開關。啟用後會跳過 W3 seccomp bypass 階段，
因為 Shizuku 提供的 shell 沒有 seccomp 過濾。

## 3. App 與 profile

```sh
./gradlew :app:assembleDebug            # JDK 21；產物在 build/app/outputs/apk/debug/
adb install -r "build/app/outputs/apk/debug/LSPrivilege-v1.2(<提交數>)-arm64-v8a-debug.apk"
```

開啟 App，確認內核卡片顯示上面的版本，且選中的是內建 profile。改用命令列入口時，
`./gradlew exportKernelProfiles` 會把 PRIV1 `.bin` 寫到 `build/kernel-profiles/`，用法見
[`README_ZH.md`](../../README_ZH.md)。

## 4. 門禁執行

[`AGENTS.md`](../../AGENTS.md) 要求的前提：冷機、單一 route、乾淨開機且 KernelSU 未載入模組、
Shizuku 經 ADB 啟動。

1. 關機後重新開機，不要開啟 root 管理器的模組頁面。
2. 在 App 中執行一次攻擊。
3. 查看裝置上最新的 `Download/lsprivilege-debug-log/<時間>/` 目錄，其中有 `*.log.txt`，以及本次實際
   生效的 `profile.conf` 與送入 native 的 `profile.bin`。
4. 通過判據：`route_done status=0 clean=1/1`、`child is root!`、`exploit complete`、handoff
   `KernelSU ready`，且無 kernel panic。重複執行並記錄次數。
5. 依門禁模板把記錄歸檔為 `docs/analysis/device-gates/<編號>.md`，並保留記錄中列出的日誌檔案。
   歷史記錄見 `git show 064cd1e5^:docs/analysis/device-gates/`。

`KERNEL-PANIC-01` 在此適用：同一建置可能通過、panic、再次通過。只有同建置重現並在冷機上重跑，
才能把 panic 歸因到程式碼。

## 5. 環境探針

`tools/device-gate/probe-env.sh` 從已連線的裝置讀取上表欄位，不符時以非零退出。它是預檢，不是門禁。

```sh
bash tools/device-gate/probe-env.sh
bash tools/device-gate/probe-env.sh --release <uname -r> --loose   # 其他內核，僅報告
```
