import Foundation
import UIKit

struct ChatTurn: Codable, Equatable {
    var role: String
    var content: String
}

/// 一条可对话的通道：平台 + 真实模型 ID。
struct ChatChannel: Identifiable, Hashable {
    var provider: ProviderInfo
    var apiModel: String
    var modelName: String

    var id: String { "\(provider.slug)::\(apiModel)" }
    var title: String { modelName.isEmpty ? provider.nameZh : modelName }
    var subtitle: String { "\(provider.nameZh) · \(apiModel)" }
    var needsKey: Bool { provider.needsKey }
}

enum ChatServiceError: LocalizedError {
    case badURL
    case incompleteBase(String)
    case network(String)
    case http(Int, String)
    case emptyReply
    case badImage

    var errorDescription: String? {
        switch self {
        case .badURL:
            return "接口地址无效，请检查「密钥」页里的 Base URL。"
        case .incompleteBase(let slug):
            return "这个平台的 Base URL 还缺账号信息。到「密钥」页打开 \(slug) 的详情，把占位符填完整再试。"
        case .network(let message):
            return message
        case .http(_, let message):
            return message
        case .emptyReply:
            return "对方没有返回内容。换个模型或稍后再试。"
        case .badImage:
            return "图片没有取回来，稍后再试一次。"
        }
    }
}

final class ChatService {
    static let shared = ChatService()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    // MARK: - 地址

    static func chatURL(for provider: ProviderInfo) -> URL? {
        guard provider.isBaseReady else { return nil }
        let base = provider.resolvedApiBase.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        if provider.apiStyle == "pollinations" {
            return URL(string: base + "/openai")
        }
        return URL(string: base + "/chat/completions")
    }

    static func modelsURL(for provider: ProviderInfo) -> URL? {
        guard provider.isBaseReady else { return nil }
        let base = provider.resolvedApiBase.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return URL(string: base + "/models")
    }

    // MARK: - 文本对话（流式）

    func streamChat(channel: ChatChannel, turns: [ChatTurn], apiKey: String?) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.runStream(channel: channel, turns: turns, apiKey: apiKey) { delta in
                        continuation.yield(delta)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func runStream(
        channel: ChatChannel,
        turns: [ChatTurn],
        apiKey: String?,
        emit: @escaping (String) -> Void
    ) async throws {
        guard let url = Self.chatURL(for: channel.provider) else {
            if !channel.provider.apiBase.isEmpty && !channel.provider.isBaseReady {
                throw ChatServiceError.incompleteBase(channel.provider.nameZh)
            }
            throw ChatServiceError.badURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("freeLLM-iOS/1.0", forHTTPHeaderField: "X-Title")
        request.setValue("https://www.hackllm.biz/freellm", forHTTPHeaderField: "HTTP-Referer")
        if let key = apiKey, !key.isEmpty, channel.provider.apiStyle != "pollinations" {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "model": channel.apiModel,
            "messages": turns.map { ["role": $0.role, "content": $0.content] },
            "stream": true,
            "temperature": 0.7
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let streamed: (URLSession.AsyncBytes, URLResponse)
        do {
            streamed = try await session.bytes(for: request)
        } catch {
            throw ChatServiceError.network(NetworkDiagnostics.friendly(error))
        }
        let bytes = streamed.0
        let response = streamed.1
        guard let http = response as? HTTPURLResponse else {
            throw ChatServiceError.http(-1, "没有收到服务器响应。")
        }
        guard http.statusCode == 200 else {
            let data = try await Self.readBody(bytes, limit: 6000)
            throw ChatServiceError.http(
                http.statusCode,
                Self.friendlyError(code: http.statusCode, data: data, provider: channel.provider, retryAfter: http.value(forHTTPHeaderField: "Retry-After"))
            )
        }

        var sawContent = false
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload.isEmpty { continue }
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8),
                  let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data) else { continue }
            for choice in chunk.choices {
                if let delta = choice.delta?.content, !delta.isEmpty {
                    sawContent = true
                    emit(delta)
                }
            }
        }

        if !sawContent {
            // 有的网关不认 stream:true，会直接回整段 JSON；这时退回一次性请求。
            let text = try await runNonStream(channel: channel, turns: turns, apiKey: apiKey)
            if text.isEmpty { throw ChatServiceError.emptyReply }
            emit(text)
        }
    }

    private func runNonStream(channel: ChatChannel, turns: [ChatTurn], apiKey: String?) async throws -> String {
        guard let url = Self.chatURL(for: channel.provider) else {
            if !channel.provider.apiBase.isEmpty && !channel.provider.isBaseReady {
                throw ChatServiceError.incompleteBase(channel.provider.nameZh)
            }
            throw ChatServiceError.badURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("freeLLM-iOS/1.0", forHTTPHeaderField: "X-Title")
        if let key = apiKey, !key.isEmpty, channel.provider.apiStyle != "pollinations" {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "model": channel.apiModel,
            "messages": turns.map { ["role": $0.role, "content": $0.content] },
            "stream": false,
            "temperature": 0.7
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let loaded: (Data, URLResponse)
        do {
            loaded = try await session.data(for: request)
        } catch {
            throw ChatServiceError.network(NetworkDiagnostics.friendly(error))
        }
        let data = loaded.0
        let response = loaded.1
        guard let http = response as? HTTPURLResponse else { throw ChatServiceError.emptyReply }
        guard http.statusCode == 200 else {
            throw ChatServiceError.http(http.statusCode, Self.friendlyError(code: http.statusCode, data: data, provider: channel.provider, retryAfter: http.value(forHTTPHeaderField: "Retry-After")))
        }
        if let decoded = try? JSONDecoder().decode(CompletionResponse.self, from: data) {
            let text = decoded.choices.compactMap { $0.message?.content }.joined()
            if !text.isEmpty { return text }
        }
        return Self.extractNonStreamText(data: data)
    }

    // MARK: - 生图

    func generateImage(prompt: String, provider: ProviderInfo) async throws -> UIImage {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ChatServiceError.badImage }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: allowed),
              let url = URL(string: "https://image.pollinations.ai/prompt/\(encoded)?width=768&height=768&nologo=true&seed=\(Int.random(in: 1...999_999))") else {
            throw ChatServiceError.badURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        let loaded: (Data, URLResponse)
        do {
            loaded = try await session.data(for: request)
        } catch {
            throw ChatServiceError.network(NetworkDiagnostics.friendly(error))
        }
        let data = loaded.0
        let response = loaded.1
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw ChatServiceError.http(code, Self.friendlyError(code: code, data: data, provider: provider, retryAfter: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After")))
        }
        guard let image = UIImage(data: data) else { throw ChatServiceError.badImage }
        return image
    }

    // MARK: - 解析与错误文案

    private static func readBody(_ bytes: URLSession.AsyncBytes, limit: Int) async throws -> Data {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count >= limit { break }
        }
        return data
    }

    static func extractNonStreamText(data: Data) -> String {
        let payload = data
        if let decoded = try? JSONDecoder().decode(CompletionResponse.self, from: payload) {
            return decoded.choices.compactMap { $0.message?.content }.joined()
        }
        if let text = String(data: payload, encoding: .utf8) {
            // Pollinations 的纯文本端点，或者服务端直接回了一段话。
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.hasPrefix("{") { return trimmed }
        }
        return ""
    }

    static func friendlyError(code: Int, data: Data, provider: ProviderInfo, retryAfter: String?) -> String {
        let serverMessage = serverErrorMessage(data: data)
        switch code {
        case 401:
            return "密钥无效或没有授权（HTTP 401）。到「密钥」里重新保存后再试。"
        case 402:
            if provider.slug == "pollinations" {
                var text = "Pollinations 匿名额度用完了（HTTP 402）。同一 IP 每天约 100 条、两次之间要隔 45 秒"
                if let retryAfter = retryAfter { text += "，约 \(retryAfter) 秒后可再试" }
                return text + "。"
            }
            return "这个 Key 的余额或额度不足（HTTP 402）。" + suffix(serverMessage)
        case 403:
            return "没有权限访问这个模型（HTTP 403）。" + suffix(serverMessage)
        case 404:
            return "接口或模型不存在（HTTP 404）。检查 Base URL 和模型 ID。" + suffix(serverMessage)
        case 413:
            return "内容太长，超出免费接口的限制（HTTP 413）。"
        case 429:
            return "请求太频繁或额度用尽（HTTP 429），稍等再试。" + suffix(serverMessage)
        default:
            if code >= 500 { return "服务端出错（HTTP \(code)），稍后再试。" }
            if code < 0 { return "连不上服务器。检查网络，或到「密钥」里测一下连通性。" }
            return "请求失败（HTTP \(code)）。" + suffix(serverMessage)
        }
    }

    private static func suffix(_ message: String?) -> String {
        guard let message = message, !message.isEmpty else { return "" }
        let clipped = message.count > 160 ? String(message.prefix(160)) + "…" : message
        return "服务端说：\(clipped)"
    }

    static func serverErrorMessage(data: Data) -> String? {
        guard !data.isEmpty, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = object["error"] as? [String: Any] {
            if let message = error["message"] as? String { return message }
        }
        if let error = object["error"] as? String { return error }
        if let message = object["message"] as? String { return message }
        if let detail = object["detail"] as? String { return detail }
        return nil
    }
}

// MARK: - 流式响应结构

private struct StreamChunk: Decodable {
    var choices: [StreamChoice]
}

private struct StreamChoice: Decodable {
    var delta: StreamMessage?
    var message: StreamMessage?
}

private struct StreamMessage: Decodable {
    var content: String?
}

private struct CompletionResponse: Decodable {
    var choices: [CompletionChoice]
}

private struct CompletionChoice: Decodable {
    var message: StreamMessage?
}
