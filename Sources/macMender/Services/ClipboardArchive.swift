import CryptoKit
import Foundation
import Security

/// The encrypted index is committed last. Immutable attachments are only written once.
/// A failed unlock or decode must never be interpreted as an empty history.
struct ClipboardHistoryStore: Sendable {
    let url: URL
    var testKey: SymmetricKey?
    private var directory: URL { url.deletingLastPathComponent().appendingPathComponent("ClipboardAttachments") }
    private static let magic = Data("MMCLIP1".utf8)

    private func key(create: Bool) throws -> SymmetricKey {
        if let testKey { return testKey }
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.ryan.macMender.clipboard",
            kSecAttrAccount as String: "history"
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData as String: true]) { _, new in new } as CFDictionary, &result)
        if status == errSecSuccess, let bytes = result as? Data, bytes.count == 32 {
            return SymmetricKey(data: bytes)
        }
        guard create, status == errSecItemNotFound else { throw CocoaError(.fileReadNoPermission) }
        let key = SymmetricKey(size: .bits256)
        query[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteNoPermission) }
        return key
    }

    func load() throws -> [ClipboardEntry] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let bytes = try Data(contentsOf: url)
        guard bytes.starts(with: Self.magic) else {
            return try JSONDecoder().decode([ClipboardEntry].self, from: bytes)
        }
        let key = try key(create: false)
        let index = try AES.GCM.open(AES.GCM.SealedBox(combined: bytes.dropFirst(Self.magic.count)), using: key)
        var items = try PropertyListDecoder().decode([ClipboardEntry].self, from: index)
        for i in items.indices where items[i].format != nil {
            let name = items[i].id.uuidString
            let blob = try Data(contentsOf: directory.appendingPathComponent(name))
            items[i].payload = try AES.GCM.open(AES.GCM.SealedBox(combined: blob), using: key, authenticating: Data(name.utf8))
        }
        return items
    }

    func save(_ entries: [ClipboardEntry]) throws {
        let fm = FileManager.default
        if entries.isEmpty {
            if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
        } else {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let key = try key(create: true)
            for entry in entries {
                guard let payload = entry.payload else { continue }
                let name = entry.id.uuidString
                let file = directory.appendingPathComponent(name)
                if !fm.fileExists(atPath: file.path) {
                    let box = try AES.GCM.seal(payload, using: key, authenticating: Data(name.utf8))
                    try write(box.combined!, to: file)
                }
            }
            let index = try PropertyListEncoder().encode(entries)
            let box = try AES.GCM.seal(index, using: key)
            try write(Self.magic + box.combined!, to: url)
        }
        let live = Set(entries.map { $0.id.uuidString })
        if fm.fileExists(atPath: directory.path) {
            for name in try fm.contentsOfDirectory(atPath: directory.path) where UUID(uuidString: name) != nil && !live.contains(name) {
                try fm.removeItem(at: directory.appendingPathComponent(name))
            }
        }
    }

    private func write(_ bytes: Data, to file: URL) throws {
        let temp = directory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        guard FileManager.default.createFile(atPath: temp.path, contents: bytes, attributes: [.posixPermissions: 0o600]),
              rename(temp.path, file.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}
