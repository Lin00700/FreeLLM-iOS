import Foundation

/// 用户自定义添加的一条「平台 + 模型」草稿。
struct CustomEntryDraft {
    var providerName: String = ""
    var modelName: String = ""
    var homepage: String = ""
    var apiBase: String = ""
    var apiModel: String = ""
    var quotaNote: String = ""
    var isWebOnly: Bool = false
    var needsKey: Bool = true
    var modalities: Set<String> = ["text"]

    var trimmedProvider: String { providerName.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedModel: String { modelName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var validationMessage: String? {
        if trimmedProvider.isEmpty { return "先填平台名称" }
        if trimmedModel.isEmpty { return "先填模型名称" }
        if !apiBase.isEmpty, !apiBase.lowercased().hasPrefix("http") {
            return "Base URL 要以 http:// 或 https:// 开头"
        }
        if !isWebOnly && apiBase.isEmpty && apiModel.isEmpty {
            return "直接调接口的话，至少填 Base URL 或模型 ID；只做网页入口请勾选「仅网页入口」"
        }
        return nil
    }

    func makeEntries(slug: String, existingModelIDs: Set<String>) -> (provider: ProviderInfo, model: FreeModel) {
        let base = apiBase.trimmingCharacters(in: .whitespacesAndNewlines)
        let home = homepage.trimmingCharacters(in: .whitespacesAndNewlines)
        let types = CatalogLabels.typeOrder.filter { modalities.contains($0) }
        let provider = ProviderInfo(
            slug: slug,
            name: trimmedProvider,
            nameZh: trimmedProvider,
            homepage: home.isEmpty ? base : home,
            docs: "",
            apiBase: isWebOnly ? "" : base,
            apiStyle: isWebOnly || base.isEmpty ? "none" : "openai",
            auth: isWebOnly ? "none" : (needsKey ? "required" : "none"),
            supportsChat: types.contains("text") || types.contains("code"),
            supportsImage: types.contains("image"),
            keyHint: isWebOnly || base.isEmpty ? "" : "在平台官网申请 API Key",
            noteZh: "你添加的自定义平台。免费额度与可用性请以平台页面为准。",
            origin: "custom"
        )
        let modelID = CustomCatalog.uniqueModelID(
            slug: slug,
            raw: apiModel.isEmpty ? trimmedModel : apiModel,
            existing: existingModelIDs
        )
        let model = FreeModel(
            id: modelID,
            name: trimmedModel,
            provider: trimmedProvider,
            providerSlug: slug,
            types: types.isEmpty ? ["text"] : types,
            access: ["free-tier"],
            status: "operational",
            url: home.isEmpty ? base : home,
            context: nil,
            limit: nil,
            descZh: quotaNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "自定义条目：免费额度与条款由平台决定，请自行确认。"
                : quotaNote.trimmingCharacters(in: .whitespacesAndNewlines),
            descEn: "",
            apiModel: apiModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : apiModel.trimmingCharacters(in: .whitespacesAndNewlines),
            addedAt: CustomCatalog.todayStamp(),
            origin: "custom"
        )
        return (provider, model)
    }
}

struct CustomEntryError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum CustomCatalogError: LocalizedError {
    case empty
    case invalidJSON
    case missingName
    case noEntries

    var errorDescription: String? {
        switch self {
        case .empty: return "还没有粘贴内容"
        case .invalidJSON: return "不是合法的 JSON。检查引号、逗号和方括号是否成对。"
        case .missingName: return "有平台或模型缺少名称"
        case .noEntries: return "解析完成，但没有找到任何平台或模型"
        }
    }
}

struct CustomImportPlan {
    var providers: [ProviderInfo]
    var models: [FreeModel]
    var warnings: [String]

    var summary: String {
        var parts: [String] = []
        if !providers.isEmpty { parts.append("\(providers.count) 个平台") }
        if !models.isEmpty { parts.append("\(models.count) 个模型") }
        return parts.isEmpty ? "没有可导入的条目" : "将导入 " + parts.joined(separator: "、")
    }
}

/// 自定义条目的生成、JSON 批量导入与导出。
enum CustomCatalog {
    static let template = """
    {
      "providers": [
        {
          "name": "我的免费平台",
          "homepage": "https://example.com",
          "apiBase": "https://api.example.com/v1",
          "auth": "required",
          "models": [
            {
              "name": "示例模型",
              "apiModel": "example-model-id",
              "types": ["text"],
              "descZh": "每天 100 次免费"
            }
          ]
        }
      ]
    }
    """

    static func todayStamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    static func makeSlug(from name: String, existing: Set<String>) -> String {
        let lowered = name.lowercased()
        let scalars = lowered.unicodeScalars.map { scalar -> Character in
            if (scalar.value >= 48 && scalar.value <= 57) || (scalar.value >= 97 && scalar.value <= 122) {
                return Character(scalar)
            }
            return "-"
        }
        var base = String(scalars)
        while base.contains("--") { base = base.replacingOccurrences(of: "--", with: "-") }
        base = base.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        if base.isEmpty { base = "entry" }
        if base.count > 24 { base = String(base.prefix(24)) }
        var slug = "custom-" + base
        var index = 2
        while existing.contains(slug) {
            slug = "custom-" + base + "-\(index)"
            index += 1
        }
        return slug
    }

    static func uniqueModelID(slug: String, raw: String, existing: Set<String>) -> String {
        let lowered = raw.lowercased()
        let scalars = lowered.unicodeScalars.map { scalar -> Character in
            if (scalar.value >= 48 && scalar.value <= 57) || (scalar.value >= 97 && scalar.value <= 122) {
                return Character(scalar)
            }
            return "-"
        }
        var base = String(scalars)
        while base.contains("--") { base = base.replacingOccurrences(of: "--", with: "-") }
        base = base.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        if base.isEmpty { base = "model" }
        if base.count > 36 { base = String(base.prefix(36)) }
        var candidate = slug + "-" + base
        var index = 2
        while existing.contains(candidate) {
            candidate = slug + "-" + base + "-\(index)"
            index += 1
        }
        return candidate
    }

    // MARK: - 宽松解析

    static func parseImport(
        text: String,
        existingProviders: [ProviderInfo],
        existingModelIDs: Set<String>
    ) throws -> CustomImportPlan {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CustomCatalogError.empty }
        guard let data = trimmed.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            throw CustomCatalogError.invalidJSON
        }

        var packs: [[String: Any]] = []
        var looseModels: [[String: Any]] = []

        func collect(_ object: Any) {
            if let array = object as? [Any] {
                array.forEach(collect)
            } else if let dict = object as? [String: Any] {
                if let nested = dict["providers"] as? [Any] {
                    nested.forEach(collect)
                    if let models = dict["models"] as? [[String: Any]] {
                        looseModels.append(contentsOf: models)
                    }
                } else if dict["models"] != nil || dict["apiBase"] != nil || dict["baseUrl"] != nil
                            || dict["api_base"] != nil || dict["auth"] != nil || dict["apiStyle"] != nil {
                    packs.append(dict)
                } else if dict["providerSlug"] != nil || dict["provider"] != nil {
                    looseModels.append(dict)
                } else {
                    packs.append(dict)
                }
            }
        }
        collect(root)

        var providers = existingProviders
        var knownSlugs = Set(existingProviders.map { $0.slug })
        var namesBySlug: [String: String] = [:]
        for provider in existingProviders { namesBySlug[provider.slug] = provider.nameZh }
        var ids = existingModelIDs
        var newProviders: [ProviderInfo] = []
        var newModels: [FreeModel] = []
        var warnings: [String] = []

        func string(_ dict: [String: Any], _ keys: [String]) -> String? {
            for key in keys {
                if let value = dict[key] as? String {
                    let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { return text }
                }
                if let value = dict[key] as? NSNumber { return value.stringValue }
            }
            return nil
        }

        func boolValue(_ any: Any?) -> Bool? {
            if let value = any as? Bool { return value }
            if let value = any as? String {
                let lowered = value.lowercased()
                if ["true", "yes", "1"].contains(lowered) { return true }
                if ["false", "no", "0"].contains(lowered) { return false }
            }
            if let value = any as? NSNumber { return value.boolValue }
            return nil
        }

        func typesValue(_ dict: [String: Any]) -> [String] {
            var raw: [String] = []
            if let array = dict["types"] as? [Any] {
                raw = array.compactMap { $0 as? String }
            } else if let single = dict["type"] as? String {
                raw = single.components(separatedBy: CharacterSet(charactersIn: ",，/| "))
            } else if let single = dict["modalities"] as? String {
                raw = single.components(separatedBy: CharacterSet(charactersIn: ",，/| "))
            } else if let array = dict["modalities"] as? [Any] {
                raw = array.compactMap { $0 as? String }
            }
            let mapped = raw.map { item -> String in
                let lowered = item.lowercased().trimmingCharacters(in: .whitespaces)
                switch lowered {
                case "文本", "text", "chat", "对话": return "text"
                case "代码", "code", "coding": return "code"
                case "图像", "图片", "image", "vision", "生图": return "image"
                case "音频", "audio", "语音": return "audio"
                case "视频", "video": return "video"
                case "嵌入", "embedding", "向量": return "embedding"
                default: return lowered
                }
            }
            let filtered = CatalogLabels.typeOrder.filter { mapped.contains($0) }
            return filtered.isEmpty ? ["text"] : filtered
        }

        func makeModel(_ dict: [String: Any], slug: String, providerName: String) -> FreeModel? {
            let apiModel = string(dict, ["apiModel", "model", "modelId", "id", "model_id"])
            let name = string(dict, ["name", "modelName", "title", "nameZh"]) ?? apiModel
            guard let modelName = name else { return nil }
            let desc = string(dict, ["descZh", "desc", "description", "note", "quota", "limitText"])
                ?? "自定义条目：免费额度与条款由平台决定，请自行确认。"
            let url = string(dict, ["url", "homepage", "link", "docs"]) ?? ""
            let accessRaw = (dict["access"] as? [Any])?.compactMap { $0 as? String } ?? []
            let access = accessRaw.isEmpty ? ["free-tier"] : accessRaw
            let modelID = uniqueModelID(slug: slug, raw: apiModel ?? modelName, existing: ids)
            ids.insert(modelID)
            return FreeModel(
                id: modelID,
                name: modelName,
                provider: providerName,
                providerSlug: slug,
                types: typesValue(dict),
                access: access,
                status: "operational",
                url: url,
                context: string(dict, ["context", "ctx"]),
                limit: nil,
                descZh: desc,
                descEn: string(dict, ["descEn", "noteEn"]) ?? "",
                apiModel: apiModel,
                addedAt: todayStamp(),
                origin: "custom"
            )
        }

        // 1. 平台包
        for pack in packs {
            guard let name = string(pack, ["nameZh", "name", "title", "provider"]) else {
                warnings.append("跳过一条没有名称的平台条目")
                continue
            }
            let apiBase = string(pack, ["apiBase", "baseUrl", "base_url", "api_base", "baseURL"]) ?? ""
            let homepage = string(pack, ["homepage", "home", "url", "link"]) ?? apiBase
            let styleRaw = (string(pack, ["apiStyle", "style"]) ?? "").lowercased()
            let webOnly = boolValue(pack["webOnly"]) ?? boolValue(pack["isWebOnly"])
                ?? (styleRaw == "none" || (apiBase.isEmpty && homepage.isEmpty))
            let authRaw = (string(pack, ["auth", "keyMode"]) ?? "").lowercased()
            let needsKey = boolValue(pack["needsKey"]) ?? (authRaw != "none" && authRaw != "optional")
            let auth = webOnly ? "none" : (needsKey ? "required" : (authRaw == "optional" ? "optional" : "none"))
            let slug: String
            if let given = string(pack, ["slug"]), knownSlugs.contains(given) {
                slug = given
            } else {
                slug = makeSlug(from: name, existing: knownSlugs)
            }
            var modelDicts = (pack["models"] as? [[String: Any]]) ?? []
            if modelDicts.isEmpty, pack["apiModel"] != nil || pack["model"] != nil {
                modelDicts = [pack]
            }
            if !knownSlugs.contains(slug) {
                let provider = ProviderInfo(
                    slug: slug,
                    name: name,
                    nameZh: name,
                    homepage: homepage,
                    docs: string(pack, ["docs", "docUrl"]) ?? "",
                    apiBase: webOnly ? "" : apiBase,
                    apiStyle: webOnly || apiBase.isEmpty ? "none" : "openai",
                    auth: auth,
                    supportsChat: modelDicts.contains { typesValue($0).contains("text") || typesValue($0).contains("code") },
                    supportsImage: modelDicts.contains { typesValue($0).contains("image") },
                    keyHint: webOnly || apiBase.isEmpty ? "" : "在平台官网申请 API Key",
                    noteZh: string(pack, ["noteZh", "note", "descZh"]) ?? "从 JSON 导入的自定义平台。",
                    origin: "custom"
                )
                newProviders.append(provider)
                providers.append(provider)
                knownSlugs.insert(slug)
                namesBySlug[slug] = name
            }
            let providerName = namesBySlug[slug] ?? name
            for dict in modelDicts {
                if let model = makeModel(dict, slug: slug, providerName: providerName) {
                    newModels.append(model)
                } else {
                    warnings.append("平台「\(name)」下有一条模型缺名称，已跳过")
                }
            }
        }

        // 2. 只有模型的条目，挂到已有平台（内置或刚导入的）
        for dict in looseModels {
            guard let slug = string(dict, ["providerSlug", "provider_slug", "provider"]) else {
                warnings.append("跳过一条没有 providerSlug 的模型")
                continue
            }
            guard let providerName = namesBySlug[slug] else {
                warnings.append("找不到平台「\(slug)」，这条模型需要先导入平台")
                continue
            }
            if let model = makeModel(dict, slug: slug, providerName: providerName) {
                newModels.append(model)
            } else {
                warnings.append("模型条目缺名称，已跳过")
            }
        }

        guard !newProviders.isEmpty || !newModels.isEmpty else {
            throw CustomCatalogError.noEntries
        }
        return CustomImportPlan(providers: newProviders, models: newModels, warnings: warnings)
    }

    /// 把自定义条目导出成可再次导入的 JSON。
    static func exportJSON(providers: [ProviderInfo], models: [FreeModel]) -> String {
        var providerObjects: [[String: Any]] = []
        let slugs = Set(providers.map { $0.slug })
        for provider in providers {
            var object: [String: Any] = [
                "name": provider.nameZh,
                "homepage": provider.homepage,
                "apiBase": provider.apiBase,
                "auth": provider.auth,
                "noteZh": provider.noteZh
            ]
            if provider.isWebOnly || provider.apiBase.isEmpty { object["webOnly"] = true }
            let children = models.filter { $0.providerSlug == provider.slug }.map { model -> [String: Any] in
                var item: [String: Any] = [
                    "name": model.name,
                    "types": model.types,
                    "descZh": model.descZh
                ]
                if let apiModel = model.apiModel { item["apiModel"] = apiModel }
                if !model.url.isEmpty { item["url"] = model.url }
                if let context = model.context { item["context"] = context }
                return item
            }
            object["models"] = children
            providerObjects.append(object)
        }
        let orphanModels = models.filter { !slugs.contains($0.providerSlug) }.map { model -> [String: Any] in
            var item: [String: Any] = [
                "name": model.name,
                "providerSlug": model.providerSlug,
                "types": model.types,
                "descZh": model.descZh
            ]
            if let apiModel = model.apiModel { item["apiModel"] = apiModel }
            if !model.url.isEmpty { item["url"] = model.url }
            return item
        }
        var root: [String: Any] = ["providers": providerObjects]
        if !orphanModels.isEmpty { root["models"] = orphanModels }
        guard let data = try? JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
        ), let text = String(data: data, encoding: .utf8) else {
            return template
        }
        return text
    }
}
