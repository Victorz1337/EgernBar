import Foundation
import Testing
@testable import EgernBar

@Suite("真实系统（只读）与仓库卫生")
struct RepositoryTests {
    @Test("可以在真实系统上注册变化通知，注销也不出错")
    func realObservation() {
        let queue = DispatchQueue(label: "EgernBarTests")
        var observation = SystemVPN().observeChanges(queue: queue, onEvent: {})
        #expect(observation != nil)
        observation = nil
        queue.sync {}
    }

    @Test("源码和脚本里没有写死的 UUID、个人目录或 IP 地址")
    func noPersonalData() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let forbidden = [
            "[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}",  // UUID
            "/Users/[A-Za-z0-9]+",                                 // 个人目录
            "\\b([0-9]{1,3}\\.){3}[0-9]{1,3}\\b",                  // IP 地址
        ]
        var files = ["README.md", "README.en.md", "Package.swift", "LICENSE"].map { root.appending(path: $0) }
        for folder in ["Sources", "Tests", "scripts"] {
            files += FileManager.default.enumerator(at: root.appending(path: folder), includingPropertiesForKeys: [.isRegularFileKey])?
                .compactMap { $0 as? URL }
                .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true && $0.lastPathComponent != ".DS_Store" } ?? []
        }
        #expect(files.count > 15)
        for file in files where file != URL(filePath: #filePath) {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for pattern in forbidden {
                #expect(text.range(of: pattern, options: .regularExpression) == nil, "\(file.lastPathComponent) 含有不应公开的内容")
            }
        }
    }
}
