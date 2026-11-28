import Foundation
import Combine
import Security

/// API Key 只放在本机的 Keychain，不写日志、不进备份明文的偏好项。
final class KeychainStore: ObservableObject {
    @Published private(set) var savedSlugs: Set<String> = []

    private let service = "com.lin.freellm.apikey"

    init() {
        refresh()
    }

    func has(_ slug: String) -> Bool { savedSlugs.contains(slug) }

    func refresh() {
        var found: Set<String> = []
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let items = result as? [[String: Any]] {
            for item in items {
                if let account = item[kSecAttrAccount as String] as? String {
                    found.insert(account)
                }
            }
        }
        savedSlugs = found
    }

    func key(for slug: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: slug,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let text = String(data: data, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    func save(_ key: String, for slug: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return false }
        delete(for: slug)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: slug,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecSuccess {
            savedSlugs.insert(slug)
            return true
        }
        return false
    }

    func delete(for slug: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: slug
        ]
        SecItemDelete(query as CFDictionary)
        savedSlugs.remove(slug)
    }

    /// 取对话要用的密钥；免密钥通道返回 nil。
    func effectiveKey(for provider: ProviderInfo) -> String? {
        if let key = key(for: provider.slug) { return key }
        if provider.slug == "opencode" { return "public" }
        return nil
    }
}
