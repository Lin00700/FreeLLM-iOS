import Foundation
import Combine

/// 收藏的模型 ID，存在 UserDefaults，跨启动保留。
final class FavoritesStore: ObservableObject {
    @Published private(set) var ids: Set<String> = []

    private let storageKey = "freellm.favoriteModels"

    init() {
        ids = Set(UserDefaults.standard.stringArray(forKey: storageKey) ?? [])
    }

    func contains(_ id: String) -> Bool { ids.contains(id) }

    func toggle(_ id: String) {
        if ids.contains(id) {
            ids.remove(id)
        } else {
            ids.insert(id)
        }
        persist()
    }

    func remove(_ id: String) {
        ids.remove(id)
        persist()
    }

    private func persist() {
        UserDefaults.standard.set(Array(ids).sorted(), forKey: storageKey)
    }
}
