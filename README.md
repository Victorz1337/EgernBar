# EgernBar

简体中文 | [English](README.en.md) · [![CI](https://github.com/Victorz1337/EgernBar/actions/workflows/ci.yml/badge.svg)](https://github.com/Victorz1337/EgernBar/actions/workflows/ci.yml)

A lightweight, zero-polling native macOS menu bar companion for Egern VPN.

一个轻巧的 macOS 菜单栏小工具，用来查看和开关 Egern 的 VPN。

Egern 是 iPhone / iPad App，在 Apple 芯片的 Mac 上也能运行，但没有菜单栏图标。EgernBar 补上了这一块：抬头就能看到有没有连上，点一下就能连接或断开，不用再切到 Egern 窗口。

> 非官方的独立开源小工具，与 Egern 及其开发者无关，也不会修改 Egern 本体。

![菜单栏图标的四种状态与 App 图标](docs/icon-preview.png)

## 特性

- **一眼看出状态**：菜单栏里是一只小松鼠，自动适应浅色和深色菜单栏
  - 实心：已连接
  - 空心：未连接
  - 半透明：正在连接或断开
  - 更淡的空心：没有检测到 Egern 的 VPN 配置
- **一键开关**：在菜单里直接连接或断开，并显示已连接时长
- **失败会告诉你**：请求被拒绝、没连上或没断开，都会弹出提示
- **只管 Egern**：按 App 标识识别，不会碰 Shadowrocket 等其他 VPN
- **安静**：不联网、不写日志、不收集任何数据，没有第三方依赖
- **开机自动启动**：可选，默认关闭

菜单长这样（快捷键在菜单打开时有效）：

```text
Egern：已连接 · 00:25:10
断开 Egern              ⌘K
打开 Egern              ⌘O
──────────────────────────
开机自动启动
退出 EgernBar           ⌘Q
```

## 为什么省电

- **没有轮询**：平时完全休眠，系统通知“VPN 或网络有变化”时才读一次状态
- **合并通知**：一次连接或断开会触发好几条系统通知，150 毫秒内的只处理一次
- **计时器用完就停**：只有菜单打开并且已连接时，才每秒刷新一次时长，菜单一关就停
- **静态图标**：没有动画，图标没变就不重绘
- **不开子进程**：直接调用系统接口，不会反复执行外部命令

## 安装

需要：

- Apple 芯片的 Mac，macOS 14 或更高版本
- 已安装 Egern，并且在 Egern 里成功连接过一次（这时系统才会建立 VPN 配置）
- Xcode 命令行工具，Swift 6.0 或更高版本。没有的话，在“终端”运行 `xcode-select --install`

打开“终端”，复制并运行以下命令：

```bash
git clone https://github.com/Victorz1337/EgernBar.git
cd EgernBar
./scripts/install.sh
open /Applications/EgernBar.app
```

脚本会编译、签名，并安装到“应用程序”文件夹。打开后，点菜单栏里的小松鼠就能用了。

更新时，在仓库目录运行 `git pull --ff-only` 获取最新代码，再运行 `./scripts/install.sh`。脚本会把旧版本移到废纸篓。如果 EgernBar 正在运行，脚本会自动退出并重新打开它。

只编译、不安装：

```bash
./scripts/build.sh    # 产物在 build/EgernBar.app
```

默认使用本机临时签名（ad-hoc），适合自己编译自己用。要分发给别人，请换成自己的开发者证书，并另行公证：

```bash
CODESIGN_IDENTITY="Developer ID Application: …" ./scripts/build.sh
```

## 开机自动启动

默认关闭。在菜单里点一下“开机自动启动”就会打上勾，再点一下取消。它会出现在“系统设置 › 通用 › 登录项”里，也可以在那里管理。

也可以用命令开关：

```bash
/Applications/EgernBar.app/Contents/MacOS/EgernBar --login-item on
/Applications/EgernBar.app/Contents/MacOS/EgernBar --login-item off
```

更新 EgernBar 之后，建议看一眼勾还在不在。如果开机时没有自动启动，取消后重新勾选一次。

## 卸载

1. 在菜单里取消勾选“开机自动启动”
2. 点“退出 EgernBar”
3. 在“应用程序”文件夹里把 EgernBar 移到废纸篓

EgernBar 不改动 Egern，也不改动 VPN 配置，卸载后 Egern 照常使用。

## 常见问题

**显示“未检测到 Egern VPN 配置”**

打开 Egern 连接一次，并允许它添加 VPN 配置。之后 EgernBar 会自动识别，不用重启。

**断开后又自己连上了**

如果这条 VPN 开启了“按需连接”，系统会在需要时自动重连，这不是 EgernBar 触发的。关闭按需连接后就能保持断开。

**菜单栏里找不到小松鼠**

图标太多时，它可能被屏幕刘海挡住，退出几个其他菜单栏 App 再看看。macOS 26 及以上还可以在“系统设置 › 菜单栏”里确认 EgernBar 允许显示。

**想确认它工作是否正常**

运行只读自检，它不会改变网络状态：

```bash
/Applications/EgernBar.app/Contents/MacOS/EgernBar --probe
```

它会显示是否识别到 Egern、当前状态与时长，以及系统通知是否注册成功。输出中的服务 ID 只显示前 4 位，但会列出其他 VPN 的名称，公开分享前请先看一眼。

## 工作原理

全部使用 macOS 的公开接口：

- **识别**：在系统网络配置（SCDynamicStore）里查找 App 标识为 `com.bytecrossing.Egern` 的 VPN 服务，找不到再按名称 `Egern` 查找。服务 ID 每台电脑都不同，所以每次现查，不写死
- **监听**：SCNetworkConnection 的状态回调，加上 SCDynamicStore 的变化通知；电脑从睡眠中唤醒时再同步一次
- **开关**：`SCNetworkConnectionStart` 和 `SCNetworkConnectionStop`，与系统自带的 `scutil --nc start/stop` 是同一组接口。请求发出后会继续核对实际状态，8 秒没有反应就提示
- **自启**：系统的 SMAppService，不写 LaunchAgent 文件

## 开发

```bash
swift test                                          # 单元测试，不会操作真实的 VPN
swift run IconTool preview docs/icon-preview.png    # 重新生成上面的图标预览
```

```text
Sources/EgernBar/VPN    识别服务、读取状态、监听变化、发出连接或断开请求
Sources/EgernBar/UI     菜单内容、下拉菜单、提示框
Sources/EgernBar/App    启动流程、开机自启、打开 Egern、只读自检
Sources/SquirrelIcon    松鼠矢量图形与菜单栏图标
Sources/IconTool        生成 App 图标和预览图的小工具，不会打进 App
Tests/EgernBarTests     单元测试，使用模拟的 VPN 系统
scripts                 编译、打包和安装脚本
```

## 免责声明

EgernBar 是非官方的独立开源项目，与 Egern 及其开发者没有任何关联，也未获其认可或赞助。它不修改 Egern 本体，不读取节点、订阅或任何凭证。“Egern”名称归其权利人所有，这里仅用于说明用途。松鼠图标为本项目原创绘制，没有使用 Egern 的图片素材。

软件按“现状”提供，不附带任何保证，使用风险自负。请遵守当地法律法规。

## 许可证

[MIT](LICENSE)
