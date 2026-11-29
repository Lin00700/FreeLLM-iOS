import Foundation

// MARK: - 目录数据模型

/// 一份完整的免费模型目录：18 个平台 + 153 个免费入口。
struct DirectoryDocument: Codable {
    var schemaVersion: Int
    var source: String
    var catalogURL: String
    var copyURL: String
    var fetchedAt: String
    var typeNames: [String: String]
    var accessNames: [String: String]
    var providers: [ProviderInfo]
    var models: [FreeModel]

    func provider(slug: String) -> ProviderInfo? {
        providers.first { $0.slug == slug }
    }

    func models(of slug: String) -> [FreeModel] {
        models.filter { $0.providerSlug == slug }
    }

    /// 可用于 API 对话的模型（有真实模型 ID，且属于文本或代码模态）。
    func chatModels(of slug: String) -> [FreeModel] {
        models(of: slug).filter { $0.isChatCapable && $0.apiModel != nil }
    }
}

struct ProviderInfo: Codable, Identifiable, Hashable {
    var slug: String
    var name: String
    var nameZh: String
    var homepage: String
    var docs: String
    var apiBase: String
    /// openai / pollinations / none
    var apiStyle: String
    /// none / optional / required
    var auth: String
    var supportsChat: Bool
    var supportsImage: Bool
    var keyHint: String
    var noteZh: String
    /// 来源：nil = 内置原目录；"extended" = 内置扩充；"custom" = 用户自己添加。
    var origin: String?

    var id: String { slug }
    var homepageURL: URL? { URL(string: homepage) }
    var docsURL: URL? { URL(string: docs) }
    var apiBaseURL: URL? { URL(string: apiBase) }

    var needsKey: Bool { auth == "required" }
    var keyOptional: Bool { auth == "optional" }
    var hasAPI: Bool { apiStyle != "none" && !apiBase.isEmpty }
    var isWebOnly: Bool { apiStyle == "none" }
    var isExtended: Bool { origin == "extended" }
    var isCustom: Bool { origin == "custom" }

    /// 接口说明里显示的对话端点。
    var chatEndpointText: String {
        guard hasAPI else { return "无公开 API" }
        let base = resolvedApiBase
        if apiStyle == "pollinations" { return "\(base)/openai" }
        return "\(base)/chat/completions"
    }

    /// Base URL 里的大括号占位符，例如 Cloudflare 的 {account_id}。
    var basePlaceholders: [String] {
        guard let regex = try? NSRegularExpression(pattern: #"\{([A-Za-z0-9_]+)\}"#) else { return [] }
        let ns = apiBase as NSString
        let matches = regex.matches(in: apiBase, options: [], range: NSRange(location: 0, length: ns.length))
        var seen: [String] = []
        for match in matches where match.numberOfRanges >= 2 {
            let token = ns.substring(with: match.range(at: 1))
            if !seen.contains(token) { seen.append(token) }
        }
        return seen
    }

    /// 把 {account_id} 之类的占位符换成本机保存的值。
    var resolvedApiBase: String {
        var text = apiBase
        for token in basePlaceholders {
            let key = "freellm.basevar.\(slug).\(token)"
            let value = UserDefaults.standard.string(forKey: key) ?? ""
            if !value.isEmpty {
                text = text.replacingOccurrences(of: "{\(token)}", with: value)
            }
        }
        return text
    }

    var isBaseReady: Bool { hasAPI && !resolvedApiBase.contains("{") }
}

struct FreeModel: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var provider: String
    var providerSlug: String
    var types: [String]
    var access: [String]
    var status: String
    var url: String
    var context: String?
    var limit: Int?
    var descZh: String
    var descEn: String
    var apiModel: String?
    var addedAt: String?
    /// 来源：nil = 内置原目录；"extended" = 内置扩充；"custom" = 用户自己添加。
    var origin: String?

    var isCustom: Bool { origin == "custom" }
    var isExtended: Bool { origin == "extended" }

    var urlValue: URL? { URL(string: url) }
    var mayTrain: Bool { access.contains("data-training") }
    var isDegraded: Bool { status == "degraded" }
    var isChatCapable: Bool { types.contains("text") || types.contains("code") }

    var typeLabelList: [String] { types.map { CatalogLabels.type($0) } }
    var modalityText: String { typeLabelList.joined(separator: " / ") }

    var accessLabelList: [String] {
        access
            .filter { ["free-tier", "free-forever", "no-signup", "no-card", "signup-credits", "card-required", "open-source"].contains($0) }
            .map { CatalogLabels.access($0) }
    }

    var accessText: String { accessLabelList.joined(separator: " · ") }

    var addedDateText: String {
        guard let addedAt = addedAt else { return "—" }
        return String(addedAt.prefix(10))
    }
}

/// 中文标签映射：与 hackllm.biz 的简体中文版一致。
enum CatalogLabels {
    static let types: [String: String] = [
        "text": "文本", "image": "图像", "audio": "音频", "video": "视频",
        "code": "代码", "embedding": "嵌入"
    ]

    static let access: [String: String] = [
        "free-tier": "免费额度", "no-card": "无需绑卡", "no-signup": "无需注册",
        "free-forever": "免费使用", "signup-credits": "注册赠金",
        "card-required": "需要绑卡", "data-training": "数据可能用于训练",
        "open-source": "开源"
    ]

    static func type(_ key: String) -> String { types[key] ?? key }
    static func access(_ key: String) -> String { access[key] ?? key }

    static let typeOrder = ["text", "code", "image", "audio", "video", "embedding"]
    static let accessOrder = ["no-signup", "no-card", "free-forever", "free-tier", "signup-credits", "open-source", "card-required", "data-training"]
}

// MARK: - 远程目录（hackllm.biz/catalog.js）

struct RemoteCatalog: Decodable {
    var free: [RemoteItem]
}

struct RemoteItem: Decodable {
    var id: String
    var name: String
    var provider: String
    var providerSlug: String
    var type: [String]
    var access: [String]
    var status: String?
    var url: String
    var context: String?
    var limit: Int?
    var addedAt: String?
    var tags: [String]?
}

// MARK: - 筛选条件

struct DirectoryFilter: Equatable {
    var query: String = ""
    var modality: String? = nil
    var access: String? = nil
    var provider: String? = nil

    var isActive: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || modality != nil || access != nil || provider != nil
    }

    func matches(_ model: FreeModel) -> Bool {
        if let modality = modality, !model.types.contains(modality) { return false }
        if let access = access, !model.access.contains(access) { return false }
        if let provider = provider, model.providerSlug != provider { return false }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !text.isEmpty {
            let haystack = ([model.name, model.provider, model.id, model.descZh, model.descEn]
                + model.types.map { CatalogLabels.type($0) }
                + model.access.map { CatalogLabels.access($0) })
                .joined(separator: " ")
                .lowercased()
            if !haystack.contains(text) { return false }
        }
        return true
    }
}
