import Foundation

/// `EgernBar --probe`：只读自检。
///
/// 打印识别结果、当前状态和通知注册情况后立即退出。不启动界面，也不会调用任何连接或断开接口。
enum Probe {
    static func run(system: any VPNSystem = SystemVPN(), print: (String) -> Void = { Swift.print($0) }) -> Int32 {
        print("EgernBar 只读自检（不会改变网络状态）")
        let version = ProcessInfo.processInfo.operatingSystemVersion
        print("系统：macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)")

        let services = system.services()
        guard let egern = VPNService.egern(in: services) else {
            print("✗ 未检测到 Egern VPN 配置（系统中共有 \(services.count) 条 VPN 服务）")
            return 1
        }
        let others = services.filter { $0 != egern }.map { $0.name ?? $0.bundleID ?? "未命名" }
        print("✓ 识别到 Egern：\(egern.bundleID ?? "无 bundle ID")，服务 ID \(egern.id.prefix(4))…（已隐藏）")
        print("  已忽略其他 VPN：\(others.isEmpty ? "无" : others.joined(separator: "、"))")

        let queue = DispatchQueue(label: "EgernBar.probe")
        let clock = ContinuousClock()
        let pushed = DispatchSemaphore(value: 0)
        guard let session = system.openSession(serviceID: egern.id, queue: queue, onEvent: { pushed.signal() }) else {
            print("✗ 无法打开 Egern 的 VPN 会话")
            return 1
        }
        var phase = TunnelPhase.unavailable
        let cost = clock.measure { phase = session.phase() }
        let now = Date()
        print("✓ 当前状态：\(MenuContent(phase: phase, now: now).status)")
        if case .connected(let since?) = phase {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            print("  连接开始时间：\(formatter.string(from: since))")
            print("  已连接时长：\(MenuContent.duration(from: since, to: now))")
        }
        print("  单次读取耗时：\(cost.formatted(.units(allowed: [.milliseconds], width: .narrow, fractionalPart: .show(length: 2))))")

        let observation = system.observeChanges(queue: queue, onEvent: {})
        // 已连接时，系统会在订阅后立刻推送一次当前状态，借此确认通知真的能送达
        let received = pushed.wait(timeout: .now() + 1) == .success
        print("\(session.isObserving ? "✓" : "✗") 连接状态通知（SCNetworkConnection）：\(session.isObserving ? "注册成功" : "注册失败")\(received ? "，已收到系统推送" : "")")
        print("\(observation != nil ? "✓" : "✗") 配置与网络变化通知（SCDynamicStore）：\(observation != nil ? "注册成功" : "注册失败")")
        print("  Egern 位置：\(EgernLauncher.appURL?.path ?? "未找到")")
        print("  开机自动启动：\(LoginItem.statusDescription)")
        return session.isObserving && observation != nil ? 0 : 1
    }
}
