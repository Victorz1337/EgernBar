import AppKit

let arguments = CommandLine.arguments.dropFirst()
switch arguments.first {
case "--probe":
    exit(Probe.run())
case "--login-item":
    exit(LoginItem.runCommand(arguments.dropFirst().first))
default:
    break
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)  // 只在菜单栏出现，不占程序坞
app.run()
