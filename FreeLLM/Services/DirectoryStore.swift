import Foundation
import Combine

/// 目录数据仓库：内置 hackllm.biz 原目录 + 扩充的国内外免费平台 + 用户自定义条目。
/// 联网同步只替换原目录部分，扩充条目和自定义条目都会保留。
@MainActor
final class DirectoryStore: ObservableObject {
    @Published private(set) var doc: DirectoryDocument
    @Published private(set) var syncing = false
    @Published private(set) var lastSync: Date?
    @Published var syncError: String?

    @Published private(set) var customProviders: [ProviderInfo] = []
    @Published private(set) var customModels: [FreeModel] = []
    @Published var customError: String?

    private var baseDoc: DirectoryDocument

    private static let cacheFileName = "freellm_directory_cache.json"
    private static let customFileName = "freellm_custom.json"
    private static let lastSyncKey = "freellm.lastSync"

    init() {
        let base = Self.loadCache() ?? Self.loadBundled()
        baseDoc = base
        let custom = Self.loadCustom()
        customProviders = custom.providers
        customModels = custom.models
        doc = Self.mergeDisplay(base: base, providers: custom.providers, models: custom.models)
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

    var customCountsText: String {
        "\(customProviders.count) 个自定义平台 · \(customModels.count) 个自定义模型"
    }

    var hasCustomEntries: Bool { !customProviders.isEmpty || !customModels.isEmpty }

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
            let catalogText = try await Self.fetchText(baseDoc.catalogURL)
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
            if let copyText = try? await Self.fetchText(baseDoc.copyURL) {
                descriptions = Self.parseDescriptions(from: copyText)
            }

            let remoteModels = merge(remote: remote.free, descriptions: descriptions)
            let preserved = baseDoc.models.filter { $0.origin == "extended" }
            var seen = Set<String>()
            var mergedModels: [FreeModel] = []
            for model in remoteModels + preserved where !seen.contains(model.id) {
                seen.insert(model.id)
                mergedModels.append(model)
            }

            let mergedProviders = merge(providers: remote.free)
            let stamp = Self.dateString(Date())

            let newDoc = DirectoryDocument(
                schemaVersion: Self.schemaVersion,
                source: baseDoc.source,
                catalogURL: baseDoc.catalogURL,
                copyURL: baseDoc.copyURL,
                fetchedAt: stamp,
                typeNames: baseDoc.typeNames,
                accessNames: baseDoc.accessNames,
                providers: mergedProviders,
                models: mergedModels
            )

            try Self.saveCache(newDoc)
            baseDoc = newDoc
            rebuild()
            lastSync = Date()
            UserDefaults.standard.set(lastSync, forKey: Self.lastSyncKey)
        } catch {
            syncError = NetworkDiagnostics.friendly(error)
        }
    }

    /// 丢掉联网缓存，回到安装包里自带的那一份；自定义条目保留。
    func restoreBundled() {
        try? FileManager.default.removeItem(at: Self.cacheURL)
        baseDoc = Self.loadBundled()
        rebuild()
        lastSync = nil
        syncError = nil
        UserDefaults.standard.removeObject(forKey: Self.lastSyncKey)
    }

    // MARK: - 自定义条目

    @discardableResult
    func addCustom(_ draft: CustomEntryDraft) throws -> (provider: ProviderInfo, model: FreeModel) {
        if let message = draft.validationMessage {
            throw CustomEntryError(message: message)
        }
        let name = draft.trimmedProvider
        let existingCustom = customProviders.first { $0.nameZh == name }
        let slug = existingCustom?.slug
            ?? CustomCatalog.makeSlug(from: name, existing: Set(doc.providers.map { $0.slug }))
        let entries = draft.makeEntries(slug: slug, existingModelIDs: Set(doc.models.map { $0.id }))
        addCustomEntries(
            providers: existingCustom == nil ? [entries.provider] : [],
            models: [entries.model]
        )
        return (existingCustom ?? entries.provider, entries.model)
    }

    /// 直接写入一批已经构造好的自定义条目（导入用）。
    func addCustomEntries(providers: [ProviderInfo], models: [FreeModel]) {
        let knownSlugs = Set(doc.providers.map { $0.slug })
        let knownIDs = Set(doc.models.map { $0.id })
        let newProviders = providers.filter { !knownSlugs.contains($0.slug) }
        let newModels = models.filter { !knownIDs.contains($0.id) }
        customProviders.append(contentsOf: newProviders)
        customModels.append(contentsOf: newModels)
        persistCustom()
        rebuild()
    }

    func importCustomJSON(_ text: String) throws -> CustomImportPlan {
        let plan = try CustomCatalog.parseImport(
            text: text,
            existingProviders: doc.providers,
            existingModelIDs: Set(doc.models.map { $0.id })
        )
        addCustomEntries(providers: plan.providers, models: plan.models)
        return plan
    }

    var customExportText: String {
        CustomCatalog.exportJSON(providers: customProviders, models: customModels)
    }

    func deleteCustomModel(id: String) {
        customModels.removeAll { $0.id == id }
        let usedSlugs = Set(customModels.map { $0.providerSlug })
        customProviders.removeAll { !usedSlugs.contains($0.slug) }
        persistCustom()
        rebuild()
    }

    func deleteCustomProvider(slug: String) {
        customModels.removeAll { $0.providerSlug == slug }
        customProviders.removeAll { $0.slug == slug }
        persistCustom()
        rebuild()
    }

    // MARK: - 合并

    private func rebuild() {
        doc = Self.mergeDisplay(base: baseDoc, providers: customProviders, models: customModels)
    }

    private static func mergeDisplay(
        base: DirectoryDocument,
        providers: [ProviderInfo],
        models: [FreeModel]
    ) -> DirectoryDocument {
        var mergedProviders = base.providers
        var slugs = Set(mergedProviders.map { $0.slug })
        for provider in providers where !slugs.contains(provider.slug) {
            slugs.insert(provider.slug)
            mergedProviders.append(provider)
        }
        var mergedModels = base.models
        var ids = Set(mergedModels.map { $0.id })
        for model in models where !ids.contains(model.id) {
            ids.insert(model.id)
            mergedModels.append(model)
        }
        return DirectoryDocument(
            schemaVersion: base.schemaVersion,
            source: base.source,
            catalogURL: base.catalogURL,
            copyURL: base.copyURL,
            fetchedAt: base.fetchedAt,
            typeNames: base.typeNames,
            accessNames: base.accessNames,
            providers: mergedProviders,
            models: mergedModels
        )
    }

    /// 只替换来自 hackllm.biz 的部分；扩充条目（origin=extended）原样保留。
    private func merge(remote: [RemoteItem], descriptions: [Int: String]) -> [FreeModel] {
        var previous: [String: FreeModel] = [:]
        for model in baseDoc.models { previous[model.id] = model }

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
                addedAt: item.addedAt,
                origin: nil
            )
        }
    }

    private func merge(providers remote: [RemoteItem]) -> [ProviderInfo] {
        var list = baseDoc.providers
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
                noteZh: "同步时新出现的平台，暂未收录接口信息。",
                origin: nil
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

    static let schemaVersion = 2

    private static var cacheURL: URL {
        baseDirectory.appendingPathComponent(cacheFileName)
    }

    private static var customURL: URL {
        baseDirectory.appendingPathComponent(customFileName)
    }

    private static var baseDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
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
              doc.schemaVersion == schemaVersion,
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

    private struct CustomFile: Codable {
        var schemaVersion: Int
        var providers: [ProviderInfo]
        var models: [FreeModel]
    }

    private static func loadCustom() -> CustomFile {
        guard let data = try? Data(contentsOf: customURL),
              let file = try? JSONDecoder().decode(CustomFile.self, from: data) else {
            return CustomFile(schemaVersion: 1, providers: [], models: [])
        }
        return file
    }

    private func persistCustom() {
        let file = CustomFile(schemaVersion: 1, providers: customProviders, models: customModels)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        do {
            let data = try encoder.encode(file)
            try FileManager.default.createDirectory(
                at: Self.customURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: Self.customURL, options: .atomic)
            customError = nil
        } catch {
            customError = "自定义条目没能写到本机：\(error.localizedDescription)"
        }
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
        request.timeoutInterval = 25
        request.setValue("FreeLLM-iOS/1.0 (iPhone)", forHTTPHeaderField: "User-Agent")
        let config: URLSessionConfiguration = .ephemeral
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 40
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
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
        schemaVersion: 2,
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
