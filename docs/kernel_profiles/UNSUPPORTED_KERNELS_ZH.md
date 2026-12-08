# 已知被修補的內核

> English version: [UNSUPPORTED_KERNELS.md](UNSUPPORTED_KERNELS.md)

`uname -r` 對到 profile，不代表這個內核可用。每個 backend 都需要 CVE-2026-43499 的漏洞原語：
pselect/futex 這條鏈之所以能留下一個懸空的 `rt_mutex_waiter`，是因為 `remove_waiter()` 在把
waiter 從佇列移除時還會讀 `current`。已經不這樣做的內核表示 rtmutex UAF 修補已合入，任何
profile 都救不回來——profile 只提供幾何（符號與結構體偏移），不是漏洞本身。

這類內核列在下表，**不得**寫入 `index.conf`。沒有對應條目時 App 會繼續拒絕執行，這才是正確行為。

| 內核 release | 裝置 | 結論 |
|---|---|---|
| `6.1.172-android14-11-g1c369adfa332-ab16037590` | Lenovo Xiaoxin Pad Pro 12.7（`TB375FC`），`TB373FU` 國際版韌體系統更新後 | **不支援**。rtmutex UAF 修補已存在：`remove_waiter()` 不再讀 `current`。提取器對這個映像以退出碼 `6` 拒絕。 |

## 證據

受測映像：從更新後的裝置取得的 64 MiB `boot.img`（header v4，`kernel_size` 16,668,786 bytes）。

```
sha256  368ce817cc24fe3cc5f3a4f3dd1c2daa65b43eef20a7516cbdbb785f85ce5e4a
```

用本樹的提取器重現：

```sh
(cd tools/extract_rs && cargo build --release)
build/extract/release/lsprivilege-extract boot.img --analysis
```

提取器宣告 `rust-version = "1.97.1"`；若本機 stable 工具鏈較舊，在 `cargo build` 那行加上
`--ignore-rust-version`。

`--analysis` 的輸出（退出碼 `0`；漏洞警告走 stderr，並讓分析繼續跑完其餘幾何）：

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

三條 route 仍顯示 `available`，那行只代表符號解析得到、middleware 的呼叫點可達，不代表競爭能
改到任何東西：真正的閘門是 `primitive`，這裡是 `unavailable`。

同一個映像上用 `--format conf` 會在寫出 profile 前停下：

```text
info: kallsyms layout pre-6.4 recovered (102911 symbols)
error: kernel already fixed the vulnerability: remove_waiter()@0x102109c never reads current (no mrs sp_el0); rtmutex UAF fix is present
```

退出碼 `6`，不會產生 `--out` 檔案。

## 評估過但不可行的做法

- **拿鄰近的 6.1 profile**（`6.1.162-…`、`6.1.157-…`）：App 要求 `uname -r` 精確匹配，而且那些
  內核的結構體佈局與這個映像不同，合併會被拒絕，硬用也是錯的幾何。
- **照這個映像手工寫 profile**：偏移可以取出來，但執行會停在競爭——目標物件已經不會懸空。
  README 的 T1–T8 沒有一項能通過，這種 profile 只是拿掉 App 的拒絕，換來一次必發的核心記憶體錯誤。
- **換 route**：三條 middleware route 共用同一個原語，差別只在懸空 waiter 怎麼產生，不是修補是否
  適用。

## 什麼時候新增一列

寫任何 profile 之前先對映像跑 `--analysis`。若 `primitive` 顯示 `unavailable` 並指出修補，就在
上表加一列、附上證據輸出，然後停手：這裡沒有東西可以登記。若之後的韌體恢復了可用的原語，那個
內核照[適配指南](README_ZH.md)取得 profile，並從本清單移除。
