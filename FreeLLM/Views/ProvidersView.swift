import SwiftUI

struct ProvidersView: View {
    @EnvironmentObject private var directory: DirectoryStore
    @EnvironmentObject private var keys: KeychainStore

    @State private var results: [String: ProbeResult] = [:]
    @State private var testing = false

    private var anonymous: [ProviderInfo] {
        sorted(directory.doc.providers.filter { $0.hasAPI && ($0.auth == "none" || $0.auth == "optional") })
    }

    private var keyed: [ProviderInfo] {
        sorted(directory.doc.providers.filter { $0.hasAPI && $0.auth == "required" })
    }

    private var testable: [ProviderInfo] {
        directory.doc.providers.filter { $0.hasAPI && (keys.has($0.slug) || $0.auth == "none") }
    }

    private var okCount: Int { results.values.filter { $0.ok }.count }

    private var fastest: Int? { results.values.filter { $0.ok }.map { $0.latencyMS }.min() }

    private func sorted(_ list: [ProviderInfo]) -> [ProviderInfo] {
        guard !results.isEmpty else { return list }
        return list.sorted { left, right in
            let l = results[left.slug]
            let r = results[right.slug]
            if (l?.ok ?? false) != (r?.ok ?? false) { return (l?.ok ?? false) && !(r?.ok ?? false) }
            if let l = l, let r = r, l.ok, r.ok, l.latencyMS != r.latencyMS { return l.latencyMS < r.latencyMS }
            return left.nameZh < right.nameZh
        }
    }

    private var webOnly: [ProviderInfo] {
        directory.doc.providers.filter { $0.isWebOnly }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        InkHeader(title: "密钥台", subtitle: "\(directory.doc.providers.count) 个平台 · Key 只留在本机", seal: "钥")
                        Text("免费平台大多要一个自己的 API Key。密钥用系统 Keychain 保存在这台手机上，不上传、不写日志；换 Key 或删 Key 都在平台详情里。")
                            .font(.system(size: 12))
                            .foregroundColor(Ink.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)

                        speedCard

                        if !anonymous.isEmpty {
                            section(title: "免密钥直连", note: "不用注册，点开就能用。", providers: anonymous)
                        }
                        if !keyed.isEmpty {
                            section(title: "需要 API Key", note: "到各平台官网免费申请，粘进来即可。", providers: keyed)
                        }
                        if !webOnly.isEmpty {
                            section(title: "只能网页使用", note: "没有公开 API，用内置浏览器打开。", providers: webOnly)
                        }

                        Text("提醒：免费额度、模型和条款由各服务商随时调整；对不上时以平台页面为准。")
                            .font(.system(size: 10.5))
                            .foregroundColor(Ink.inkFaint)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 32)
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var speedCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    InkSectionLabel(text: "一键全测")
                    Spacer()
                    Button {
                        runAllTests()
                    } label: {
                        HStack(spacing: 5) {
                            if testing {
                                ProgressView().scaleEffect(0.6)
                            } else {
                                Image(systemName: "bolt.horizontal.circle")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(testing ? "测试中…" : "一键全测")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Ink.indigo)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Ink.indigo.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    .disabled(testing || testable.isEmpty)
                }
                Text(testable.isEmpty
                     ? "先到下面各平台详情里保存 Key，或使用免密钥平台，再回来一键测速。"
                     : "并发测 \(testable.count) 个已配好的平台（GET /models），按可用与延迟排序。")
                    .font(.system(size: 11))
                    .foregroundColor(Ink.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
                if !results.isEmpty {
                    HStack(spacing: 8) {
                        StatusDot(text: "可用 \(okCount)/\(results.count)", tint: okCount > 0 ? Ink.moss : Ink.cinnabar)
                        if let fastest = fastest {
                            Text("最快 \(fastest) ms")
                                .font(Ink.mono(10.5))
                                .foregroundColor(Ink.inkFaint)
                        }
                        Spacer()
                        Button("清空") {
                            withAnimation { results = [:] }
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Ink.inkFaint)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func runAllTests() {
        let targets = testable
        guard !targets.isEmpty else { return }
        testing = true
        results = [:]
        Task { @MainActor in
            await withTaskGroup(of: (String, ProbeResult).self) { group in
                for provider in targets {
                    let key = keys.effectiveKey(for: provider)
                    group.addTask {
                        let result = await ConnectionTester.probe(provider: provider, key: key)
                        return (provider.slug, result)
                    }
                }
                for await (slug, result) in group {
                    results[slug] = result
                }
            }
            testing = false
        }
    }

    private func section(title: String, note: String, providers: [ProviderInfo]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(title)
                    .font(Ink.serif(17, .semibold))
                    .foregroundColor(Ink.ink)
                Text("\(providers.count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Ink.inkFaint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Ink.ink.opacity(0.06)))
                Spacer()
            }
            Text(note)
                .font(.system(size: 11))
                .foregroundColor(Ink.inkFaint)
            VStack(spacing: 8) {
                ForEach(providers) { provider in
                    NavigationLink {
                        ProviderDetailView(provider: provider)
                    } label: {
                        ProviderRow(provider: provider, hasKey: keys.has(provider.slug), probe: results[provider.slug])
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ProviderRow: View {
    let provider: ProviderInfo
    let hasKey: Bool
    var probe: ProbeResult? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Ink.indigo.opacity(0.10))
                Text(String(provider.nameZh.prefix(1)))
                    .font(Ink.serif(17, .semibold))
                    .foregroundColor(Ink.indigo)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text(provider.nameZh)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundColor(Ink.ink)
                Text(provider.hasAPI ? provider.apiBase : "浏览器内使用")
                    .font(Ink.mono(10))
                    .foregroundColor(Ink.inkFaint)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            statusTag
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Ink.inkFaint.opacity(0.6))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.surface))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Ink.hairline, lineWidth: 1))
    }

    @ViewBuilder
    private var statusTag: some View {
        if let probe = probe {
            if probe.ok {
                InkTag(text: "\(probe.latencyMS) ms", tint: Ink.moss)
            } else {
                InkTag(text: "失败", tint: Ink.cinnabar)
            }
        } else if provider.isWebOnly {
            InkTag(text: "网页", tint: Ink.inkFaint)
        } else if provider.auth == "none" {
            InkTag(text: "免密钥", tint: Ink.moss)
        } else if provider.auth == "optional" && !hasKey {
            InkTag(text: "可匿名", tint: Ink.moss)
        } else if hasKey {
            InkTag(text: "已保存", tint: Ink.moss)
        } else {
            InkTag(text: "未设置", tint: Ink.gold)
        }
    }
}
