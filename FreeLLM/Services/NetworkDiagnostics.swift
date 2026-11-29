import Foundation

/// 把系统网络错误翻译成能照着做的中文提示，避免只显示一句英文或一直转圈。
enum NetworkDiagnostics {
    static func friendly(_ error: Error) -> String {
        if let chatError = error as? ChatServiceError {
            return chatError.errorDescription ?? error.localizedDescription
        }
        if let syncError = error as? SyncError {
            return syncError.errorDescription ?? error.localizedDescription
        }
        guard let urlError = error as? URLError else {
            return error.localizedDescription
        }
        switch urlError.code {
        case .notConnectedToInternet:
            return "这台 iPhone 现在没有联网。请检查「设置 → 免费LLM → 无线数据」是否允许，以及代理 / VPN 是否把网络拦断了。"
        case .timedOut:
            return "请求超时：等了 25 秒对方还没回应。可能是网络慢、代理不通，或这个免费接口正忙；换条通道或稍后再试。"
        case .cannotFindHost, .dnsLookupFailed:
            return "找不到服务器地址。检查 Base URL 是否写对，或 DNS / 代理是否正常。"
        case .cannotConnectToHost:
            return "连不上服务器。对方可能宕机，或当前网络限制了它；换条通道试试。"
        case .networkConnectionLost:
            return "连接中途断了。免费接口有时会掐长连接，重发一次或换条通道。"
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot:
            return "HTTPS 证书校验失败。多半是代理在中间拦截，关掉代理或换网络再试。"
        case .appTransportSecurityRequiresSecureConnection:
            return "这个地址要求 HTTPS。把 Base URL 改成 https:// 开头。"
        case .cancelled:
            return "请求已取消。"
        case .internationalRoamingOff:
            return "数据漫游关着，当前网络连不出国。"
        case .dataNotAllowed:
            return "当前网络不允许这个 App 走数据，检查「设置 → 蜂窝网络」。"
        case .badURL, .unsupportedURL:
            return "接口地址无效，检查 Base URL 是否完整。"
        default:
            return "网络出错（\(urlError.code.rawValue)）：\(urlError.localizedDescription)"
        }
    }
}
