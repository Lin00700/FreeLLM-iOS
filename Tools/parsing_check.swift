import Foundation

/// 在 Linux 上单独验证目录解析：catalog.js / copy.js 抽取、额度说明正则、内置 JSON 解码。
@main
struct ParsingCheck {
    static func main() throws {
        let base = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
        let repo = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : base

        let catalogText = try String(contentsOfFile: base + "/catalog.js", encoding: .utf8)
        guard let data = CatalogParsing.extractJSONObject(from: catalogText) else {
            fatalError("catalog.js 里没抽到 JSON")
        }
        let remote = try JSONDecoder().decode(RemoteCatalog.self, from: data)
        print("remote models:", remote.free.count)
        guard remote.free.count == 153 else { fatalError("期望 153 条") }

        let copyText = try String(contentsOfFile: base + "/copy.js", encoding: .utf8)
        let desc = CatalogParsing.parseDescriptions(from: copyText)
        print("descriptions:", desc.count)
        let usedLimits = Set(remote.free.compactMap { $0.limit })
        let missing = usedLimits.filter { desc[$0] == nil }.sorted()
        print("missing desc:", missing)
        guard missing.isEmpty else { fatalError("有额度说明没解析到") }
        print("desc[0]:", desc[0] ?? "nil")
        print("desc[74]:", desc[74] ?? "nil")

        let bundledURL = URL(fileURLWithPath: repo + "/FreeLLM/Resources/freellm_directory.json")
        let bundled = try Data(contentsOf: bundledURL)
        let doc = try JSONDecoder().decode(DirectoryDocument.self, from: bundled)
        print("bundled models:", doc.models.count, "providers:", doc.providers.count)
        guard doc.models.count == 153, doc.providers.count == 18 else { fatalError("内置数据条数不对") }

        let slugs = Set(doc.providers.map { $0.slug })
        let unknown = Set(doc.models.map { $0.providerSlug }).subtracting(slugs)
        print("unknown provider slugs:", unknown)
        guard unknown.isEmpty else { fatalError("有模型的平台不在平台表里") }

        let emptyDesc = doc.models.filter { $0.descZh.isEmpty }
        print("models without descZh:", emptyDesc.count)

        let chat = doc.providers.filter { $0.supportsChat && $0.hasAPI }.map { provider in
            "\(provider.slug):\(doc.chatModels(of: provider.slug).count)"
        }
        print("chat models per provider:", chat.joined(separator: " "))

        let zai = doc.models.first { $0.id == "zai-glm-4.7-flash" }
        print("zai apiModel:", zai?.apiModel ?? "nil")
        let bai = doc.models.first { $0.id == "bai-deepseek-v4-flash" }
        print("bai apiModel:", bai?.apiModel ?? "nil")
        let poll = doc.models.first { $0.id == "openai-fast" }
        print("pollinations apiModel:", poll?.apiModel ?? "nil")

        let roundTrip = try JSONEncoder().encode(doc)
        let decoded = try JSONDecoder().decode(DirectoryDocument.self, from: roundTrip)
        print("round-trip ok:", decoded.models.count == doc.models.count)

        print("ALL CHECKS PASSED")
    }
}
