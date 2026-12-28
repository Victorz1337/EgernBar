import Foundation
import Testing
@testable import EgernBar

@Suite("服务识别")
struct VPNServiceTests {
    @Test("按 bundle ID 认出 Egern，忽略 Shadowrocket，与排列顺序无关")
    func matchesBundleID() {
        let egern = VPNService.egern(), other = VPNService.shadowrocket()
        #expect(VPNService.egern(in: [other, egern]) == egern)
        #expect(VPNService.egern(in: [egern, other]) == egern)
    }

    @Test("只有 Shadowrocket 时不会误认")
    func ignoresOthers() {
        #expect(VPNService.egern(in: [.shadowrocket()]) == nil)
        #expect(VPNService.egern(in: []) == nil)
    }

    @Test("用户给服务改过名，仍按 bundle ID 识别")
    func renamedService() {
        let renamed = VPNService(id: UUID().uuidString, name: "我的代理", bundleID: "com.bytecrossing.Egern")
        #expect(VPNService.egern(in: [.shadowrocket(), renamed]) == renamed)
    }

    @Test("bundle ID 缺失时按名称兜底，且 bundle ID 的优先级更高")
    func fallsBackToName() {
        let named = VPNService(id: UUID().uuidString, name: "Egern", bundleID: nil)
        #expect(VPNService.egern(in: [.shadowrocket(), named]) == named)
        let exact = VPNService(id: UUID().uuidString, name: "别的名字", bundleID: "com.bytecrossing.Egern")
        #expect(VPNService.egern(in: [named, exact]) == exact)
    }

    @Test("解析系统配置：只保留 VPN 类型的服务")
    func parsesDynamicStore() {
        let egernID = UUID().uuidString, rocketID = UUID().uuidString, wifiID = UUID().uuidString
        let values: [String: [String: Any]] = [
            "Setup:/Network/Service/\(egernID)": ["UserDefinedName": "Egern"],
            "Setup:/Network/Service/\(egernID)/Interface": ["Type": "VPN", "SubType": "com.bytecrossing.Egern"],
            "Setup:/Network/Service/\(rocketID)": ["UserDefinedName": "Shadowrocket"],
            "Setup:/Network/Service/\(rocketID)/Interface": ["Type": "VPN", "SubType": "com.liguangming.Shadowrocket"],
            "Setup:/Network/Service/\(wifiID)": ["UserDefinedName": "Wi-Fi"],
            "Setup:/Network/Service/\(wifiID)/Interface": ["Type": "Ethernet", "DeviceName": "en0"],
        ]
        let services = VPNService.parse(values)
        #expect(services.count == 2)
        #expect(VPNService.egern(in: services) == VPNService(id: egernID, name: "Egern", bundleID: "com.bytecrossing.Egern"))
    }
}
