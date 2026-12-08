# LSPrivilege

[English](README.md)

LSPrivilege 是一款面向 Android 的模組化內核臨時提權工具，用於在支援的內核上取得臨時 root 並載入 KernelSU、APatch 等 root 管理器。專案設計為支援多個漏洞利用後端，而非僅針對單一漏洞（目前已內建 CVE-2026-43499，後續將接入更多後端）。

> **最新版韌體不支援此方式。** 這台裝置目前收到的最新內核
> `6.1.172-android14-11-g1c369adfa332-ab16037590` 已包含 rtmutex UAF 修補，因此這個方法在該版本上
> 無效，任何 profile 都改變不了這件事。本 fork 支援的是下方[測試環境](#測試環境與測試項目)所列的內核；
> 分析輸出與已修補內核清單見[已知被修補的內核](docs/kernel_profiles/UNSUPPORTED_KERNELS_ZH.md)。

## 使用

1. 從 [KernelSU](https://github.com/tiann/KernelSU)、[SukiSU Ultra](https://github.com/SukiSU-Ultra/SukiSU-Ultra)、[BakaSU/ReSukiSU](https://github.com/Baka-SU/BakaSU)、[KowSU](https://github.com/KOWX712/KernelSU) 或 [APatch](https://github.com/bmax121/APatch) 下載並安裝管理器 APK。
2. 安裝 LSPrivilege APK 並開啟。
3. 確認內核受到支援後，點擊 **執行**。

內核必須精確匹配 `uname -r`。請在[支援裝置清單](docs/kernel_profiles/SUPPORTED_DEVICES_ZH.md)中核對內核版本。

如果啟用了 Shizuku，請先透過 ADB 啟動，再執行 LSPrivilege。點擊 LSPrivilege 的狀態卡授權。

任何自帶 `libksud.so` 或 `libapd.so` 的 root 管理器都能提供 `ksud`/`apd` 來載入模組。內建清單（KernelSU、SukiSU Ultra、ReSukiSU、BakaSU、KowSU、APatch）會自動偵測；其他管理器可在 **設定 → 根管理器** 手動選擇。缺少 `ksud`/`apd` 時，W1/W2 仍可取得 uid 0，但不會載入模組。

## 測試環境與測試項目

本分支的開發與門禁只在一套環境上進行：Lenovo Xiaoxin Pad Pro 12.7（`TB375FC`）刷入 `TB373FU` 國際版韌體，以 KernelSU v3.3.1 的 LKM 模式取得 root，並以 Shizuku-Next v14.0.42（`moe.shizuku.privileged.api`）作為 shell 入口。內建 profile `6.1.138-android14-11-g151cf2b6bfbe-ab13719792` 正好對應這個內核。

> **這台目前跑在不支援的內核上。** 系統更新把裝置帶到
> `6.1.172-android14-11-g1c369adfa332-ab16037590`，該版已合入 rtmutex UAF 修補
> （`remove_waiter()` 不再讀 `current`）。缺少的原語無法用 profile 補回，提取器對這個映像也以
> 退出碼 `6` 拒絕，因此本 fork 不支援它。下方測試項目描述的是最後一個受支援的內核；分析輸出已
> 保存在[已知被修補的內核](docs/kernel_profiles/UNSUPPORTED_KERNELS_ZH.md)。

| # | 測試項目 | 做法 | 通過判據 |
|---|---|---|---|
| T1 | 內核版本匹配 | `adb shell uname -r` | 輸出 `6.1.138-android14-11-g151cf2b6bfbe-ab13719792` |
| T2 | 內建 profile 命中 | App 的內核卡片，或執行環境探針 | 卡片顯示該 release，且 `index.conf` 已收錄 |
| T3 | 環境預檢 | `bash tools/device-gate/probe-env.sh` | 0 項不符，退出碼 0 |
| T4 | Shizuku shell 入口 | 用 ADB 啟動 Shizuku-Next 並授權，再開啟 **透過 Shizuku 執行** | server 以 shell 身分執行，日誌跳過 W3 |
| T5 | route 命中與寫入驗證 | 冷機、單一 route，執行一次攻擊 | `route_done status=0 clean=1/1` |
| T6 | uid 0 handoff | 同一次執行 | `child is root!`、`exploit complete`、`KernelSU ready` |
| T7 | 穩定性 | 冷機重複執行並記錄次數 | 無 kernel panic；若 panic，依 `KERNEL-PANIC-01` 同構建復現 |
| T8 | 取證 | 讀取 `Download/lsprivilege-debug-log/<時間>/` | 有 `*.log.txt`，以及本次使用的 `profile.conf` 與 `profile.bin` |

Shizuku 請用 ADB 啟動，不要用它的 root 模式或開機自啟：root 啟動的 server 本身已是 uid 0，結果就無法歸因到 route。

這套環境目前還沒有真機門禁記錄；只有依 `docs/analysis/device-gates/` 格式歸檔的執行才算數。完整設定步驟見[裝置測試環境](docs/development/device-test-environment_ZH.md)。

APK 掛在 [v1.2-tb375fc release](https://github.com/shunyungwang/GostLock-TB375FC/releases/tag/v1.2-tb375fc)（debug 簽章）。

## 新增內核 profile

無需重新打包 App 即可匯入 profile：

- **解析完整包連結**：輸入完整 OTA ZIP 的連結。
- **解析本機映像**：選擇 `boot.img`，可附加 `xbl_config.img`。
- **匯入 offsets.conf（v2）**：選擇 HOCON profile。舊的 JSON 報告透過 **匯入 offsets.json（v1）** 在 App 內轉換。

提取結果是尚未驗證的候選 profile。App 會在執行前檢查缺少或無效的欄位；產生成功不代表裝置已受到支援。驗證與內建登記流程見[適配指南](docs/kernel_profiles/README_ZH.md)。

聯發科的映像位址提取與已 root 裝置的補充取值流程見[聯發科指南](docs/kernel_profiles/MEDIATEK_ZH.md)。

## 命令列工具

<details>
<summary>匯出 profile 並執行原生程式</summary>

需要 Android NDK、`make`、Gradle 與 ADB。透過 adb shell 執行時會跳過 App 的 seccomp 繞過階段。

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
<summary>編譯並執行偏移提取器</summary>

需要 Rust。提取器支援 boot 映像、完整 OTA ZIP 或 HTTP(S) 連結。

```sh
(cd tools/extract_rs && cargo build --release)
build/extract/release/lsprivilege-extract boot.img --xbl-config xbl_config.img --format conf --out profile.conf
build/extract/release/lsprivilege-extract OTA.zip --format conf --out profile.conf
```

在 App 中匯入 `profile.conf`。沒有 `xbl_config.img` 時省略 `--xbl-config`。若 `remove_waiter()` 已修復，提取器會以退出碼 `6` 拒絕該內核。

</details>

## 參考

- [Profile 結構](docs/kernel_profiles/PROFILE_SCHEMA_ZH.md)與[執行預設值](docs/kernel_profiles/defaults_ZH.md)
- [裝置測試環境：TB375FC 刷 TB373FU 韌體](docs/development/device-test-environment_ZH.md)
- [原生核心](src/core/README_ZH.md)
- [新增元件](docs/development/adding-a-component_ZH.md)、[工程規範](docs/development/engineering-standards_ZH.md)與[文件規範](docs/development/documentation-standards_ZH.md)

## 來源與授權條款

採用 [Apache License 2.0](LICENSE)，基於以下專案：

- [NebuSec/CyberMeowfia](https://github.com/NebuSec/CyberMeowfia)
- [JoinChang/ghostlock-oneplus](https://github.com/JoinChang/ghostlock-oneplus)
- [x-spy/CVE-2026-43499-popsicle](https://github.com/x-spy/CVE-2026-43499-popsicle)
