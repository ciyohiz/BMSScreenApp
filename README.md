# BMS 屏 iOS 配套 App

给 `豆包-bms20261120`（DA14585 BMS 显示屏）用的 iPhone 工具：蓝牙连接、SUOTA 固件升级、七个显示开关。自用，走 TrollStore 免签安装。

协议已经和固件源码对齐，参照物是 `tools/pc_suota.py` 与 `安卓APP/BmsScreenCtrl`（两者都是验证过能用的）。

## 目录结构

```
BMSScreenApp/
├─ project.yml                     # XcodeGen 工程描述（不手写 pbxproj）
├─ .github/workflows/build-ipa.yml  # 云端打包：推上去自动出 ipa
└─ BMSScreen/
   ├─ App/          BMSScreenApp.swift, RootView.swift
   ├─ Core/
   │  ├─ BLECentral.swift   扫描 / 连接 / 串行写入
   │  ├─ SUOTAProfile.swift 协议常量、状态码、七个开关定义
   │  ├─ SUOTAUpdater.swift 升级状态机
   │  ├─ ScreenConfig.swift 开关写入 + 只读诊断
   │  ├─ FirmwareFile.swift 镜像读取、70 51 校验、XOR
   │  └─ EventLog.swift     日志
   ├─ Views/        ScanView / OTAView / ConfigView / LogView
   └─ Resources/    Info.plist, Assets.xcassets
```

## 出包（不用 Mac）

1. GitHub 建空仓库（私有即可），把这个目录推上去：
   ```bash
   git remote add origin git@github.com:<你的账号>/BMSScreenApp.git
   git push -u origin main
   ```
2. 仓库 **Actions → Build IPA → Run workflow**，等 3～5 分钟。
3. 运行记录底部下载 Artifact `BMSScreen-ipa`，解压得 `BMSScreen.ipa`。
4. 传到手机，TrollStore 打开安装。

Bundle ID `com.chenyonghua.bmsscreen`，要改在 `project.yml` 里改 `PRODUCT_BUNDLE_IDENTIFIER`。

## 使用流程

- **设备页**：扫描（带 `OTA` 标记的是广告里含 FEF5 的屏）→ 连接。屏幕平时在扫电池，只在上电后的广播窗口能被连，搜不到就断电重上电。
- **升级页**：选 `fw_image_1*.img`，页面会显示大小、块数、文件头 `70 51` 校验、尾部 XOR → 开始升级。
- **屏设置页**：七个开关 + FE06/FE07 只读诊断，连上会自动读一次当前值。
- **日志页**：全流程时间戳，出问题看这里。

## SUOTA 协议（已按固件核对）

服务 `FEF5`，特征是 SDK 6.0.24 原厂值（不是公开文档里那套 `…7120`）：

| 特征 | UUID |
| --- | --- |
| MEM_DEV | `8082CAA8-41A6-4021-91C6-56F9B954CC34` |
| GPIO_MAP | `724249F0-5EC3-4B5F-8804-42345AF08651` |
| MEM_INFO | `6C53DB25-47A1-45FE-A022-7C92FB334FD4` |
| PATCH_LEN | `9D84B9A3-000C-49D8-9183-855B673FDA31` |
| PATCH_DATA | `457871E8-D516-4CA1-9116-57D0B17B9CB2` |
| STATUS | `5F78DF94-798C-46F5-990A-B3EB6A065C88` |

流程：

1. 打开 STATUS 通知
2. 写 GPIO_MAP = `0x05060300`（SPI 引脚映射；不写或写错，第一块之后 flash 就失联，报 `0x14 INVAL_PRODUCT_HDR`）
3. 等 1.8 s，让屏幕断电池、熄屏
4. 写 MEM_DEV = `0x13000000`（镜像写入 SPI flash bank 0），等状态 `0x10 IMG_STARTED`
5. 每块：写 PATCH_LEN（**2 字节**小端，块长）→ 写 PATCH_DATA → 等状态 `0x00` 或 `0x02`
6. 写 MEM_DEV = `0xFE000000`（结束），等状态 `0x02 CMP_OK`；`0x04` = CRC 失败
7. 设备约 1.5 s 后自动重启

**尾部 XOR**：镜像末尾要追加 1 字节，使整包异或结果为 0。App 自动计算并追加，日志里会打印这个字节。

**状态码**：`0x00 OK`、`0x02 CMP_OK`、`0x04 CRC_ERR`、`0x05 PATCH_LEN_ERR`、`0x06 EXT_MEM_WRITE_ERR`、`0x09 INVAL_IMG_BANK`、`0x0A INVAL_IMG_HDR`、`0x10 IMG_STARTED`、`0x13 INVAL_IMG_SIZE`、`0x14 INVAL_PRODUCT_HDR`、`0x15 SAME_IMG_ERR`、`0x16 EXT_MEM_READ_ERR`。

**注意 `0x15 SAME_IMG_ERR`**：固件开了 `SUOTAR_DO_NOT_ALLOW_SAME_IMAGE`，把同一个版本号 + 时间戳的镜像反复推会被拒绝，验证时要用新编译的版本。

## 显示开关

七个 1 字节特征，都挂在 SUOTA 服务里，写入立即生效并存到屏幕 flash（`0x3F000`）：

| 特征 | 作用 | 值 |
| --- | --- | --- |
| FE01 | 白色主题 | 0 深色 / 1 白底黑字 |
| FE02 | 反色 | 0/1 |
| FE03 | 水平镜像 | 0/1 |
| FE04 | 垂直镜像 | 0/1 |
| FE05 | 旋转 180° | 0/1 |
| FE08 | BGR 色序 | 0/1 |
| FE09 | 铁塔优先 | 0 极空优先 / 1 铁塔优先 |
| FE06 | 设置记录（只读） | 4 字节 |
| FE07 | OTA 诊断（只读） | 8 字节 |

## 已知限制

- iOS 拿不到外设 MAC，多台屏只能靠系统的 peripheral UUID 区分（同一台在 App 里是稳定的），MAC 还得在屏上看。
- iOS 不能主动设 MTU，实际按系统协商值走（一般 185，可写 182 字节/块）；低于 67 时 App 会提示传输偏慢。
- 升级中断连不会自动续传，屏幕重新上电即回到旧固件。
- 只推 SUOTA 镜像；`fw_multi_part_spi.bin` 整包仍用 SmartSnippets Toolbox 手动烧。
