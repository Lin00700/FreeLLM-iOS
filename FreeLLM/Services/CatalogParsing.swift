import Foundation

/// 目录文本解析：只依赖 Foundation，方便单独验证。
enum CatalogParsing {
    /// catalog.js 是 `const catalog = {...};`，取第一个 `{` 到最后一个 `}` 就是 JSON。
    static func extractJSONObject(from text: String) -> Data? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else { return nil }
        return String(text[start...end]).data(using: .utf8)
    }

    /// 从 copy.js 里抽出 `note([...], 'en', 'es', 'zh')` 的中文额度说明。
    static func parseDescriptions(from source: String) -> [Int: String] {
        let pattern = #"note\(\[([0-9,\s]+)\],\s*'((?:[^'\\]|\\.)*)',\s*'((?:[^'\\]|\\.)*)',\s*'((?:[^'\\]|\\.)*)'\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return [:]
        }
        let ns = source as NSString
        let matches = regex.matches(in: source, options: [], range: NSRange(location: 0, length: ns.length))
        var result: [Int: String] = [:]
        for match in matches where match.numberOfRanges >= 5 {
            let ids = ns.substring(with: match.range(at: 1))
            let zh = unescape(ns.substring(with: match.range(at: 4)))
            for token in ids.split(separator: ",") {
                if let index = Int(token.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    result[index] = zh
                }
            }
        }
        return result
    }

    static func unescape(_ raw: String) -> String {
        var out = ""
        let chars = Array(raw)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count {
                let next = chars[i + 1]
                switch next {
                case "n": out.append("\n")
                case "t": out.append("\t")
                case "r": out.append("\r")
                case "u":
                    if i + 5 < chars.count {
                        let hex = String(chars[(i + 2)...(i + 5)])
                        if let code = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(code) {
                            out.append(Character(scalar))
                            i += 6
                            continue
                        }
                    }
                    out.append(next)
                default: out.append(next)
                }
                i += 2
            } else {
                out.append(c)
                i += 1
            }
        }
        return out
    }

    /// 把目录里的条目 ID 推断成真实可调用的模型 ID。
    static func inferredAPIModel(id: String, slug: String) -> String? {
        let providerEntries: Set<String> = [
            "openrouter", "pollinations", "huggingface-inference", "freeai", "duckai",
            "v0", "zai", "zcode", "bai", "kiosapi", "clawlabs-free-ai-models",
            "arena-direct", "opencode-zen"
        ]
        if providerEntries.contains(id) { return nil }
        switch slug {
        case "zai":
            return id.hasPrefix("zai-") ? String(id.dropFirst(4)) : id
        case "bai":
            return id.hasPrefix("bai-") ? String(id.dropFirst(4)) : id
        case "duckai":
            return id.hasPrefix("duckai-") ? String(id.dropFirst(7)) : id
        case "pollinations":
            return id == "openai-fast" ? "openai" : id
        case "v0":
            return nil
        default:
            return id
        }
    }

    static func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
