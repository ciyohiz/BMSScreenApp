# BMS屏幕设置 iOS 配套 App

给 `豆包-bms20261120`（DA14585 BMS 显示屏）用的 iPhone 工具：蓝牙连接、设备版本信息、SUOTA 固件升级、八个显示开关（两列布局）、屏幕开关与 0–255 亮度调节，以及屏幕顶部 `HH:MM` 的校时。自用，走 TrollStore 免签安装。

协议已经和固件源码对齐，参照物是 `tools/pc_suota.py` 与 `安卓APP/BmsScreenCtrl`。当前版本 `1.5.1`（build 10），对应固件 V1.23；V1.23 新增 `FE0E` 数值 ×2（剩余 Ah、电流、功率翻倍显示）。1.4.1 修复固件文件选择器；1.4.2 修复 OTA 首包 `INVAL_MEM_TYPE`；1.5.0 把固件升级移进设备页；1.5.1 把“设备信息”移到“附近设备”下方、隐藏软件/硬件版本，并让“只看 BMS-OTA”默认打开。

## 目录结构

```
BMSScreenApp/
├─ project.yml                     # XcodeGen 工程描述（不手写 pbxproj）
├─ .github/workflows/build-ipa.yml  # 云端打包：推上去自动出 ipa
└─ BMSScreen/
   ├─ App/          BMSScreenApp.swift, RootView.swift
   ├─ Core/
   │  ├─ BLECentral.swift   扫描 / 连接 / 串行写入
   │  ├─ SUOTAProfile.swift 协议常量、状态码、八个开关定义
   │  ├─ SUOTAUpdater.swift 升级状态机
   │  ├─ DeviceInfo.swift   读取 DIS 固件、型号、制造商、序列号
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

当前版本 `1.5.1`（build 10）用这条流水线构建，产物放 `dist\BMSScreen.ipa`；`dist\BMSScreen-v1.5.1.ipa` 是本版带版本号的副本，`BMSScreen-v1.5.0.ipa`、`BMSScreen-v1.4.2.ipa` 留作回退。

Bundle ID `com.chenyonghua.bmsscreen`，要改在 `project.yml` 里改 `PRODUCT_BUNDLE_IDENTIFIER`。

## 使用流程

- **设备页**：扫描（带 `OTA` 标记的是广告里含 FEF5 的屏）→ 连接。屏幕平时在扫电池，只在上电后的广播窗口能被连，搜不到就断电重上电。连接成功后：
  - “附近设备”里“只看 BMS-OTA”默认打开；关闭后显示附近全部 BLE 设备。
  - “附近设备”下面是“设备信息”：只显示固件版本（0x2A26）、型号、制造商和可用的序列号，不再显示软件版本、硬件版本。
  - “设备信息”下面出现“固件升级”卡片，选 `fw_image_1*.img`，显示大小、块数、文件头 `70 51` 校验、尾部 XOR → 开始升级。未连接时整个升级卡片不显示。
- **屏设置页**：八个显示开关（一行两个）、“屏幕与亮度”卡片、屏幕时间校时、FE06/FE07 只读诊断，连上会自动读一次当前值。
  - 屏幕开关写 `FE0C`：关 = 面板命令关闭 + 背光关，蓝牙仍保持连接；只本次运行有效，屏幕重启后自动亮。
  - 亮度滑块写 `FE0D`：0–255，0 = 背光全关，255 = 全亮；松手才写入，亮度保存到屏幕 flash，重启后保持。
  - 数值 ×2 写 `FE0E`：开 = 剩余 Ah、电流、功率按 2 倍显示；只影响屏上显示，不改原始采样和蓝牙回读值。
  - 固件 V1.21 起只有电池仪表盘，时间显示在仪表盘顶部；App 不再提供“电池仪表盘 / 时钟页面”切换。
  - 连上后 App 自动按手机时间校时一次；也可以点“同步时间”重校。屏幕没有 RTC，时间不保存，断电后重连再校。
  - 连到 V1.20 及更早固件时，校时卡片会提示不支持，先用设备页的“固件升级”把屏幕升到 V1.21。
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
2. 写 MEM_DEV = `0x13000000`（镜像写入 SPI flash bank 0），等状态 `0x10 IMG_STARTED`
3. 等 2.0 s，让屏幕断电池、熄屏，SPI 总线交接完成
4. 写 GPIO_MAP = `0x05060300`（SPI 引脚映射；不写或写错，第一块之后 flash 就失联，报 `0x14 INVAL_PRODUCT_HDR`）
5. 每块：写 PATCH_LEN（**2 字节**小端，块长）→ 写 PATCH_DATA → 等状态 `0x00` 或 `0x02`
6. 写 MEM_DEV = `0xFE000000`（结束），等状态 `0x02 CMP_OK`；`0x04` = CRC 失败
7. 设备约 1.5 s 后自动重启

**顺序不能反**：设备的 `GPIO_MAP` 处理函数要求 `mem_dev` 已经是图像设备。先写 `GPIO_MAP` 会立即回 `0x08 INVAL_MEM_TYPE`，表现为选完固件点升级后 0% 失败、一个字节都没传。

**尾部 XOR**：镜像末尾要追加 1 字节，使整包异或结果为 0。App 自动计算并追加，日志里会打印这个字节。

**状态码**：`0x00 OK`、`0x02 CMP_OK`、`0x04 CRC_ERR`、`0x05 PATCH_LEN_ERR`、`0x06 EXT_MEM_WRITE_ERR`、`0x09 INVAL_IMG_BANK`、`0x0A INVAL_IMG_HDR`、`0x10 IMG_STARTED`、`0x13 INVAL_IMG_SIZE`、`0x14 INVAL_PRODUCT_HDR`、`0x15 SAME_IMG_ERR`、`0x16 EXT_MEM_READ_ERR`。

**注意 `0x15 SAME_IMG_ERR`**：固件开了 `SUOTAR_DO_NOT_ALLOW_SAME_IMAGE`，把同一个版本号 + 时间戳的镜像反复推会被拒绝，验证时要用新编译的版本。

## 显示开关、屏幕电源与亮度

八个 1 字节显示开关，都挂在 SUOTA 服务里，写入立即生效并存到屏幕 flash（`0x3F000`）。App 里按两列网格排列：

| 特征 | 作用 | 值 |
| --- | --- | --- |
| FE01 | 白色主题 | 0 深色 / 1 白底黑字 |
| FE02 | 反色 | 0/1 |
| FE03 | 水平镜像 | 0/1 |
| FE04 | 垂直镜像 | 0/1 |
| FE05 | 旋转 180° | 0/1 |
| FE08 | BGR 色序 | 0/1 |
| FE09 | 铁塔优先 | 0 极空优先 / 1 铁塔优先 |
| FE0E | 数值 ×2 | 0 正常 / 1 剩余 Ah、电流、功率翻倍显示 |
| FE06 | 设置记录（只读） | 4 字节 |
| FE07 | OTA 诊断（只读） | 8 字节 |

屏幕电源与亮度是 V1.22 新增：

| 特征 | 作用 | 值 |
| --- | --- | --- |
| FE0C | 屏幕电源 | 1 开 / 0 关；只读回运行状态，不持久化 |
| FE0D | 背光亮度 | 0–255；0 全关，255 全亮；保存到 flash，重启保持 |

数值 ×2 是 V1.23 新增，`FE0E` 写 1 开启、写 0 关闭，保存到设置记录第 5 字节，重启后保持；只在屏上显示层相乘，原始采样不变。

## 屏幕时间校时

FE0B 仍保留在 SUOTA 服务 `FEF5` 里：

| 特征 | 作用 | 值 |
| --- | --- | --- |
| FE0B | 校时 | 7 字节：年-2000 / 月 / 日 / 时 / 分 / 秒 / 星期(0=周日，固件忽略) |

iOS 端每次连上会自动写一次手机当前时间；`FE0B` 回读值会显示在卡片右下角。时间不做持久化，屏幕断电后顶部恢复为满宽电池，重连校时后切回“3/5 电池 + 2/5 时间”。

`FE0A` 页面特征在 V1.21 固件里仍保留用于兼容旧 App，但固定返回 0，写入不再切页；新 App 不再读写它。

## 已知限制

- iOS 拿不到外设 MAC，多台屏只能靠系统的 peripheral UUID 区分（同一台在 App 里是稳定的），MAC 还得在屏上看。
- iOS 不能主动设 MTU，实际按系统协商值走（一般 185，可写 182 字节/块）；低于 67 时 App 会提示传输偏慢。
- 升级中断连不会自动续传，屏幕重新上电即回到旧固件。
- 只推 SUOTA 镜像；`fw_multi_part_spi.bin` 整包仍用 SmartSnippets Toolbox 手动烧。
- iOS 侧的校时、屏幕开关、亮度和数值 ×2 只在代码层与云端编译验证过，还没上真机 + 真实屏联调；首测重点看：连接后是否自动校时、开关是否真的熄屏/亮屏、亮度滑块低档是否不闪、数值 ×2 是否让剩余 Ah/电流/功率立即翻倍、重启后亮度和数值 ×2 是否保持。
