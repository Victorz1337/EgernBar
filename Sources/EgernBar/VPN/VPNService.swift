import Foundation

/// 目标 App 的固定信息
enum EgernApp {
    static let bundleID = "com.bytecrossing.Egern"
    static let displayName = "Egern"
    static let fallbackPath = "/Applications/Egern.app"
}

/// 系统中登记的一条 VPN 服务（任何 App 的）
struct VPNService: Equatable, Sendable {
    /// 系统分配的服务 ID。每台电脑都不同，重装或重建 VPN 配置后也会变，所以只能现查，不能写死。
    let id: String
    let name: String?
    /// 创建这条 VPN 的 App
    let bundleID: String?
}

extension VPNService {
    /// 从所有 VPN 服务里找出 Egern 的那一条：先认 bundle ID，认不出再按服务名兜底。
    static func egern(in services: [VPNService]) -> VPNService? {
        services.first { $0.bundleID?.caseInsensitiveCompare(EgernApp.bundleID) == .orderedSame }
            ?? services.first { $0.name?.caseInsensitiveCompare(EgernApp.displayName) == .orderedSame }
    }

    /// 解析 SCDynamicStore 中的 `Setup:/Network/Service/<ID>` 与 `…/<ID>/Interface` 键值
    static func parse(_ values: [String: [String: Any]]) -> [VPNService] {
        values.compactMap { key, interface -> VPNService? in
            let parts = key.split(separator: "/")
            guard parts.count == 5, parts[4] == "Interface", interface["Type"] as? String == "VPN" else { return nil }
            let id = String(parts[3])
            let service = values["Setup:/Network/Service/\(id)"]
            return VPNService(id: id, name: service?["UserDefinedName"] as? String, bundleID: interface["SubType"] as? String)
        }
        .sorted { $0.id < $1.id }
    }
}
