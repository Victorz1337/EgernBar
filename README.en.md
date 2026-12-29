# EgernBar

[简体中文](README.md) | English · [![CI](https://github.com/Victorz1337/EgernBar/actions/workflows/ci.yml/badge.svg)](https://github.com/Victorz1337/EgernBar/actions/workflows/ci.yml)

A lightweight, zero-polling native macOS menu bar companion for Egern VPN.

Egern’s iPhone and iPad app runs on Apple silicon Macs, but it has no menu bar icon. EgernBar adds a squirrel to the menu bar so you can check your VPN status, connect, or disconnect without switching to Egern.

> EgernBar is an independent, unofficial project. It has no affiliation with Egern or its developers and leaves the Egern app unchanged.

![Four squirrel status icons on light and dark menu bars, with the EgernBar app icon below](docs/icon-preview.png)

## Features

The squirrel adapts to light and dark menu bars. From left to right, the four icons in the preview mean the following.

1. **Solid** = Connected
2. **Outline** = Disconnected
3. **Translucent** = Connecting / Disconnecting
4. **Faint outline** = Egern VPN profile not found

- Connect or disconnect from the menu and see how long you’ve been connected.
- Get an alert if macOS rejects a request or the VPN fails to connect or disconnect.
- Control Egern independently of other VPNs such as Shadowrocket.
- Choose whether to launch EgernBar at login. It’s off by default.

EgernBar makes no network requests of its own, writes no logs, collects no personal data, and has no third-party dependencies.

### Menu example

The menu is currently in Simplified Chinese. Here’s what you’ll see while connected, with English translations on the right. Shortcuts work while the menu is open.

```text
Egern：已连接 · 00:25:10        Egern connected for 00:25:10
断开 Egern              ⌘K    Disconnect Egern
打开 Egern              ⌘O    Open Egern
──────────────────────────
开机自动启动                  Launch at Login
退出 EgernBar           ⌘Q    Quit EgernBar
```

When disconnected, the ⌘K item changes to **连接 Egern** (Connect Egern).

## Why it stays ultra-low power

- **No polling.** While idle, EgernBar waits for macOS to report a change in the VPN or network.
- **Fewer status checks.** A single connection change can trigger several notifications. EgernBar groups those that arrive within 150 ms into one refresh.
- **A timer only when needed.** The elapsed time updates once a second while you’re connected and the menu is open. Close the menu and the timer stops.
- **Static icons.** The squirrel only redraws when its appearance changes.
- **Native APIs.** EgernBar talks directly to macOS without launching command-line tools.

## Installation and Build

You’ll need an Apple silicon Mac running macOS 14 or later. Install Egern and connect successfully at least once so macOS creates the VPN profile.

Building from source requires Xcode Command Line Tools with Swift 6.0 or later. If you don’t have the tools, run `xcode-select --install` in Terminal and follow the prompts.

In Terminal, run these commands to download, build, sign, install, and open EgernBar.

```bash
git clone https://github.com/Victorz1337/EgernBar.git
cd EgernBar
./scripts/install.sh
open /Applications/EgernBar.app
```

Click the squirrel in the menu bar to get started.

To update, run `git pull --ff-only` in the repository directory, then run `./scripts/install.sh` again. The installer moves the previous version to the Trash and reopens EgernBar if it was running.

To build without installing, run the following command.

```bash
./scripts/build.sh    # Creates build/EgernBar.app
```

By default, the script uses an ad hoc signature for local use. You don’t need a developer account for this. For distribution, sign with your own Developer ID Application certificate and notarize the app separately.

```bash
CODESIGN_IDENTITY="Developer ID Application: …" ./scripts/build.sh
```

## Launch at Login

Click **开机自动启动** (Launch at Login) to enable it. A checkmark means it’s on. Click again to turn it off. You can also manage EgernBar in **System Settings › General › Login Items**.

From Terminal, use the first command to enable it or the second to disable it.

```bash
/Applications/EgernBar.app/Contents/MacOS/EgernBar --login-item on
/Applications/EgernBar.app/Contents/MacOS/EgernBar --login-item off
```

After an update, check that the menu item is still selected. If EgernBar no longer opens at login, turn the option off and back on.

## Uninstall

1. Uncheck **开机自动启动** (Launch at Login) if enabled.
2. Choose **退出 EgernBar** (Quit EgernBar).
3. In Finder, open **Applications** and move EgernBar to the Trash.

Removing EgernBar leaves Egern and its VPN profile intact.

## FAQ

**What does “未检测到 Egern VPN 配置” mean?**

EgernBar couldn’t find an Egern VPN profile. Open Egern, connect once, and allow it to add a VPN configuration when prompted. EgernBar picks up the new profile automatically.

**Why does the VPN reconnect after I disconnect?**

If Connect On Demand is enabled for the profile, macOS may reconnect automatically when an app needs the network. Turn off Connect On Demand if you want the VPN to stay disconnected.

**Where’s the squirrel?**

On a crowded menu bar, the display notch can hide the icon. Try making room by quitting a few other menu bar apps. On macOS 26 or later, also check that EgernBar is allowed to appear in **System Settings › Menu Bar**.

**How can I check whether EgernBar is working?**

Run this read-only diagnostic. It leaves your network connection unchanged.

```bash
/Applications/EgernBar.app/Contents/MacOS/EgernBar --probe
```

The output shows whether EgernBar found the profile, the current connection status and duration, and whether it registered for system notifications. Review the output before sharing it. It shows only the first four characters of the service ID but lists other VPNs by name.

## How It Works

EgernBar uses public macOS APIs.

- **Discovery.** It searches `SCDynamicStore` for a VPN service with the bundle ID `com.bytecrossing.Egern`, falling back to the service name `Egern`. Service IDs vary across Macs and can change when you recreate a profile, so EgernBar looks up the ID at runtime.
- **Status.** It listens for `SCNetworkConnection` callbacks and `SCDynamicStore` notifications. It also refreshes when your Mac wakes or you open the menu.
- **Control.** It calls `SCNetworkConnectionStart` and `SCNetworkConnectionStop`, the same APIs used by `scutil --nc start` and `scutil --nc stop`. It tracks the resulting state changes and alerts you if nothing happens within eight seconds.
- **Login items.** It registers with `SMAppService` without writing a LaunchAgent file.

## Development

```bash
swift test                                         # Leaves live VPN connections untouched
swift run IconTool preview docs/icon-preview.png    # Regenerates the icon preview
```

The tests use a simulated VPN system for connection commands. A read-only test also checks that macOS accepts notification registrations.

```text
Sources/EgernBar/VPN    Service discovery, status monitoring, and connection commands
Sources/EgernBar/UI     Menu content, menu items, and alerts
Sources/EgernBar/App    Startup, login items, opening Egern, and diagnostics
Sources/SquirrelIcon    Vector artwork and menu bar icons
Sources/IconTool        App icon and preview generator, excluded from the app bundle
Tests/EgernBarTests     Tests and simulated VPN system
scripts                 Build, packaging, and installation scripts
```

## Disclaimer

EgernBar is an independent open-source project. Egern and its developers have no affiliation with this project and do not endorse or sponsor it. EgernBar leaves the Egern app unchanged and does not read proxy server details, subscriptions, or credentials. The Egern name belongs to its respective owner and is used here solely to identify the app. The squirrel is original artwork created for this project. It uses no image assets from Egern.

The software is provided “as is” without warranty. Use it at your own risk and comply with applicable laws and regulations.

## License

[MIT](LICENSE)
