import Foundation

struct ProbeResult {
    var ok: Bool
    var status: Int
    var latencyMS: Int
    var modelCount: Int
    var samples: [String]
    var message: String
}

enum ConnectionTester {
    static func probe(provider: ProviderInfo, key: String?) async -> ProbeResult {
        guard let url = ChatService.modelsURL(for: provider) else {
            return ProbeResult(ok: false, status: -1, latencyMS: 0, modelCount: 0, samples: [], message: "这个平台没有 API 地址")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        request.setValue("freeLLM-iOS/1.0", forHTTPHeaderField: "X-Title")
        if provider.auth != "none", let key = key, !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let start = Date()
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            if code == 200 {
                let models = parseModels(data)
                let message = models.isEmpty
                    ? "连通正常，但没解析出模型列表（接口可能不回 /models）。"
                    : "连通正常，返回 \(models.count) 个模型。"
                return ProbeResult(ok: true, status: code, latencyMS: ms,
                                   modelCount: models.count, samples: Array(models.prefix(5)), message: message)
            }
            let friendly = ChatService.friendlyError(
                code: code, data: data, provider: provider,
                retryAfter: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After")
            )
            return ProbeResult(ok: false, status: code, latencyMS: ms, modelCount: 0, samples: [], message: friendly)
        } catch {
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            return ProbeResult(ok: false, status: -1, latencyMS: ms, modelCount: 0, samples: [],
                               message: "连不上：\(error.localizedDescription)")
        }
    }

    static func parseModels(_ data: Data) -> [String] {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return [] }
        if let dict = object as? [String: Any], let items = dict["data"] as? [[String: Any]] {
            return items.compactMap { $0["id"] as? String }
        }
        if let items = object as? [[String: Any]] {
            return items.compactMap { ($0["id"] as? String) ?? ($0["name"] as? String) }
        }
        return []
    }
}
