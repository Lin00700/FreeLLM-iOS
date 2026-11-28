import Foundation
import Combine

/// 目录数据仓库：内置 153 条真实数据，支持联网同步 hackllm.biz 的最新目录。
@MainActor
final class DirectoryStore: ObservableObject {
    @Published private(set) var doc: DirectoryDocument
    @Published private(set) var syncing = false
    @Published private(set) var lastSync: Date?
    @Published var syncError: String?

    private static let cacheFileName = "freellm_directory_cache.json"
    private static let lastSyncKey = "freellm.lastSync"

    init() {
        if let cached = Self.loadCache() {
            doc = cached
        } else {
            doc = Self.loadBundled()
        }
        if let stamp = UserDefaults.standard.object(forKey: Self.lastSyncKey) as? Date {
            lastSync = stamp
        }
    }

    var countsText: String {
        "\(doc.models.count) 个入口 · \(doc.providers.count) 个平台"
    }

    var fetchedText: String {
        doc.fetchedAt.isEmpty ? "内置" : doc.fetchedAt
    }

    func provider(slug: String) -> ProviderInfo? { doc.provider(slug: slug) }

    func models(of slug: String) -> [FreeModel] { doc.models(of: slug) }

    func chatModels(of slug: String) -> [FreeModel] { doc.chatModels(of: slug) }

    // MARK: - 联网同步

    func sync() async {
        guard !syncing else { return }
        syncing = true
        syncError = nil
        defer { syncing = false }

        do {
            let catalogText = try await Self.fetchText(doc.catalogURL)
            guard let catalogData = Self.extractJSONObject(from: catalogText) else {
                throw SyncError.parse("目录页面里没有找到数据段")
            }
            let remote: RemoteCatalog
            do {
                remote = try JSONDecoder().decode(RemoteCatalog.self, from: catalogData)
            } catch {
                throw SyncError.parse("目录数据格式变了，仍是旧版解析规则")
            }
            guard !remote.free.isEmpty else {
                throw SyncError.parse("目录暂时为空")
            }

            var descriptions: [Int: String] = [:]
            if let copyText = try? await Self.fetchText(doc.copyURL) {
                descriptions = Self.parseDescriptions(from: copyText)
            }

            let mergedModels = merge(remote: remote.free, descriptions: descriptions)
            let mergedProviders = merge(providers: remote.free)
            let stamp = Self.dateString(Date())

            let newDoc = DirectoryDocument(
                schemaVersion: doc.schemaVersion,
                source: doc.source,
                catalogURL: doc.catalogURL,
                copyURL: doc.copyURL,
                fetchedAt: stamp,
                typeNames: doc.typeNames,
                accessNames: doc.accessNames,
                providers: mergedProviders,
                models: mergedModels
            )

            try Self.saveCache(newDoc)
            doc = newDoc
            lastSync = Date()
            UserDefaults.standard.set(lastSync, forKey: Self.lastSyncKey)
        } catch {
            syncError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// 丢掉联网缓存，回到安装包里自带的那一份。
    func restoreBundled() {
        try? FileManager.default.removeItem(at: Self.cacheURL)
        doc = Self.loadBundled()
        lastSync = nil
        syncError = nil
        UserDefaults.standard.removeObject(forKey: Self.lastSyncKey)
    }

    // MARK: - 合并

    private func merge(remote: [RemoteItem], descriptions: [Int: String]) -> [FreeModel] {
        var previous: [String: FreeModel] = [:]
        for model in doc.models { previous[model.id] = model }

        return remote.map { item in
            let old = previous[item.id]
            let description = item.limit.flatMap { descriptions[$0] }
                ?? old?.descZh
                ?? providerNote(item.providerSlug)
            let apiModel = old?.apiModel ?? Self.inferredAPIModel(id: item.id, slug: item.providerSlug)
            return FreeModel(
                id: item.id,
                name: item.name,
                provider: item.provider,
                providerSlug: item.providerSlug,
                types: item.type,
                access: item.access,
                status: item.status ?? "operational",
                url: item.url,
                context: item.context,
                limit: item.limit,
                descZh: description,
                descEn: old?.descEn ?? "",
                apiModel: apiModel,
                addedAt: item.addedAt
            )
        }
    }

    private func merge(providers remote: [RemoteItem]) -> [ProviderInfo] {
        var list = doc.providers
        var known = Set(list.map { $0.slug })
        for item in remote where !known.contains(item.providerSlug) {
            known.insert(item.providerSlug)
            list.append(ProviderInfo(
                slug: item.providerSlug,
                name: item.provider,
                nameZh: item.provider,
                homepage: item.url,
                docs: "",
                apiBase: "",
                apiStyle: "none",
                auth: "none",
                supportsChat: false,
                supportsImage: false,
                keyHint: "",
                noteZh: "同步时新出现的平台，暂未收录接口信息。"
            ))
        }
        return list
    }

    private func providerNote(_ slug: String) -> String {
        if let note = doc.provider(slug: slug)?.noteZh, !note.isEmpty { return note }
        return "来源目录未提供单独的额度说明，具体以服务商页面为准。"
    }

    static func inferredAPIModel(id: String, slug: String) -> String? {
        CatalogParsing.inferredAPIModel(id: id, slug: slug)
    }

    // MARK: - 解析包装（实现在 CatalogParsing，便于单独验证）

    static func extractJSONObject(from text: String) -> Data? {
        CatalogParsing.extractJSONObject(from: text)
    }

    static func parseDescriptions(from source: String) -> [Int: String] {
        CatalogParsing.parseDescriptions(from: source)
    }

    static func unescape(_ raw: String) -> String {
        CatalogParsing.unescape(raw)
    }

    static func dateString(_ date: Date) -> String {
        CatalogParsing.dateString(date)
    }

    // MARK: - 读写

    private static var cacheURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent(cacheFileName)
    }

    private static func loadBundled() -> DirectoryDocument {
        guard let url = Bundle.main.url(forResource: "freellm_directory", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let doc = try? JSONDecoder().decode(DirectoryDocument.self, from: data) else {
            return DirectoryDocument.empty
        }
        return doc
    }

    private static func loadCache() -> DirectoryDocument? {
        guard let data = try? Data(contentsOf: cacheURL),
              let doc = try? JSONDecoder().decode(DirectoryDocument.self, from: data),
              doc.schemaVersion == 1,
              !doc.models.isEmpty else { return nil }
        return doc
    }

    private static func saveCache(_ doc: DirectoryDocument) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(doc)
        try FileManager.default.createDirectory(
            at: cacheURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: cacheURL, options: .atomic)
    }

    static func fetchText(_ urlString: String) async throws -> String {
        guard var components = URLComponents(string: urlString) else {
            throw SyncError.network("网址无效：\(urlString)")
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "v", value: String(Int(Date().timeIntervalSince1970))))
        components.queryItems = items
        guard let url = components.url else {
            throw SyncError.network("网址无效：\(urlString)")
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 30
        request.setValue("FreeLLM-iOS/1.0 (iPhone)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw SyncError.network("服务器返回 HTTP \(code)")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

}

enum SyncError: LocalizedError {
    case network(String)
    case parse(String)

    var errorDescription: String? {
        switch self {
        case .network(let message): return "联网失败：\(message)"
        case .parse(let message): return "解析失败：\(message)"
        }
    }
}

extension DirectoryDocument {
    static let empty = DirectoryDocument(
        schemaVersion: 1,
        source: "https://www.hackllm.biz/freellm",
        catalogURL: "https://www.hackllm.biz/catalog.js",
        copyURL: "https://www.hackllm.biz/copy.js",
        fetchedAt: "",
        typeNames: CatalogLabels.types,
        accessNames: CatalogLabels.access,
        providers: [],
        models: []
    )
}
