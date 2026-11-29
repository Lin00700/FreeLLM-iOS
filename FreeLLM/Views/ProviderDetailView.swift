import SwiftUI
import UIKit

struct ProviderDetailView: View {
    let provider: ProviderInfo

    @EnvironmentObject private var directory: DirectoryStore
    @EnvironmentObject private var keys: KeychainStore
    @State private var keyInput = ""
    @State private var customModel = ""
    @State private var probe: ProbeResult?
    @State private var probing = false
    @State private var toast: String?
    @State private var safariItem: IdentifiedURL?
    @State private var chatChannel: ChatChannel?
    @State private var baseVarInputs: [String: String] = [:]
    @State private var confirmDelete = false

    private var chatModels: [FreeModel] { directory.chatModels(of: provider.slug) }

    var body: some View {
        ZStack {
            PaperBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if provider.hasAPI {
                        interfaceCard
                        keyCard
                        testCard
                        modelsCard
                    } else {
                        webCard
                    }
                    linksCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle(provider.nameZh)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $safariItem) { item in
            SafariView(url: item.url).ignoresSafeArea()
        }
        .sheet(item: $chatChannel) { channel in
            ChatView(initialChannel: channel, isModal: true)
        }
        .overlay(alignment: .bottom) {
            if let toast = toast {
                InkToast(text: toast).padding(.bottom, 20)
            }
        }
        .onAppear {
            if customModel.isEmpty, let first = chatModels.first?.apiModel {
                customModel = first
            }
            loadBaseVariables()
        }
        .confirmationDialog("删除这个自定义平台？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除平台和它的模型", role: .destructive) {
                directory.deleteCustomProvider(slug: provider.slug)
                toast = "已删除自定义平台"
                dismissToastLater()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只会删掉你添加的这一条，不影响内置目录。")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.nameZh)
                        .font(Ink.serif(24, .semibold))
                        .foregroundColor(Ink.ink)
                    Text(provider.name)
                        .font(.system(size: 11))
                        .foregroundColor(Ink.inkFaint)
                }
                Spacer(minLength: 10)
                InkSeal(text: "钥", size: 38)
            }
            Text(provider.noteZh)
                .font(.system(size: 13))
                .foregroundColor(Ink.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var interfaceCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 12) {
                InkSectionLabel(text: "接口")
                CopyRow(label: "Base URL", value: provider.apiBase) {
                    copy(provider.apiBase, "已复制 Base URL")
                }
                CopyRow(label: "对话端点", value: provider.chatEndpointText) {
                    copy(provider.chatEndpointText, "已复制对话端点")
                }
                if !provider.basePlaceholders.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("这个地址要填账号信息才能用：")
                            .font(.system(size: 11))
                            .foregroundColor(Ink.inkFaint)
                        ForEach(provider.basePlaceholders, id: \.self) { token in
                            HStack(spacing: 8) {
                                Text("{\(token)}")
                                    .font(Ink.mono(11))
                                    .foregroundColor(Ink.indigo)
                                TextField(placeholderHint(token), text: bindingForBaseVariable(token))
                                    .font(Ink.mono(11))
                                    .textInputAutocapitalization(.never)
                                    .disableAutocorrection(true)
                                    .inkField()
                            }
                        }
                        Text("只存在本机，不会同步到任何服务器。")
                            .font(.system(size: 10))
                            .foregroundColor(Ink.inkFaint)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var keyCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    InkSectionLabel(text: "API Key")
                    Spacer()
                    if provider.auth == "none" {
                        InkTag(text: "不需要", tint: Ink.moss)
                    } else if keys.has(provider.slug) {
                        InkTag(text: "已保存", tint: Ink.moss)
                    } else {
                        InkTag(text: "未设置", tint: Ink.gold)
                    }
                }

                if provider.auth == "none" {
                    Text("这个平台匿名就能用，不用填 Key。")
                        .font(.system(size: 12))
                        .foregroundColor(Ink.inkSoft)
                } else {
                    if provider.auth == "optional" {
                        Text("可以不填 Key，直接用匿名公共通道；填了自己的 Key 会有更高额度。")
                            .font(.system(size: 11))
                            .foregroundColor(Ink.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        SecureField("粘贴 API Key", text: $keyInput)
                            .font(Ink.mono(12))
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                            .inkField()
                        Button {
                            saveKey()
                        } label: {
                            Text("保存")
                        }
                        .buttonStyle(InkGhostButtonStyle())
                        .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if !provider.keyHint.isEmpty {
                        Text(provider.keyHint)
                            .font(.system(size: 10.5))
                            .foregroundColor(Ink.inkFaint)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "lock.shield")
                            .font(.system(size: 11))
                            .foregroundColor(Ink.inkFaint)
                        Text("Key 只存本机 Keychain，可随时删除。")
                            .font(.system(size: 10.5))
                            .foregroundColor(Ink.inkFaint)
                        Spacer()
                        if keys.has(provider.slug) {
                            Button("删除") {
                                keys.delete(for: provider.slug)
                                withAnimation { toast = "已删除密钥" }
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Ink.cinnabar)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var testCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    InkSectionLabel(text: "连通测试")
                    Spacer()
                    Button {
                        runProbe()
                    } label: {
                        HStack(spacing: 5) {
                            if probing {
                                ProgressView().scaleEffect(0.6)
                            } else {
                                Image(systemName: "bolt.horizontal")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(probing ? "测试中…" : "测试")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Ink.indigo)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Ink.indigo.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    .disabled(probing)
                }
                if let probe = probe {
                    HStack(spacing: 8) {
                        StatusDot(text: probe.ok ? "连通" : "失败", tint: probe.ok ? Ink.moss : Ink.cinnabar)
                        Text("\(probe.latencyMS) ms")
                            .font(Ink.mono(10))
                            .foregroundColor(Ink.inkFaint)
                        if probe.status > 0 {
                            Text("HTTP \(probe.status)")
                                .font(Ink.mono(10))
                                .foregroundColor(Ink.inkFaint)
                        }
                        Spacer()
                    }
                    Text(probe.message)
                        .font(.system(size: 11.5))
                        .foregroundColor(probe.ok ? Ink.inkSoft : Ink.cinnabar)
                        .fixedSize(horizontal: false, vertical: true)
                    if !probe.samples.isEmpty {
                        Text(probe.samples.joined(separator: " · "))
                            .font(Ink.mono(10))
                            .foregroundColor(Ink.inkFaint)
                            .lineLimit(3)
                    }
                } else {
                    Text("发一个 GET /models 请求，确认地址、Key 和网络都通。")
                        .font(.system(size: 11))
                        .foregroundColor(Ink.inkFaint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var modelsCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    InkSectionLabel(text: "目录里的模型")
                    Spacer()
                    Text("\(chatModels.count)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Ink.inkFaint)
                }
                ForEach(chatModels.prefix(8)) { model in
                    Button {
                        openChat(modelID: model.apiModel ?? customModel, name: model.name)
                    } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(Ink.ink)
                                Text(model.apiModel ?? "—")
                                    .font(Ink.mono(10))
                                    .foregroundColor(Ink.inkFaint)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "bubble.left")
                                .font(.system(size: 12))
                                .foregroundColor(Ink.indigo)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Ink.hairline)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("手动填模型 ID")
                        .font(.system(size: 11))
                        .foregroundColor(Ink.inkFaint)
                    HStack(spacing: 8) {
                        TextField("例如 qwen/qwen3.8-27b", text: $customModel)
                            .font(Ink.mono(11))
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                            .inkField()
                        Button("对话") {
                            openChat(modelID: customModel, name: customModel)
                        }
                        .buttonStyle(InkGhostButtonStyle())
                        .disabled(customModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var webCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 8) {
                InkSectionLabel(text: "仅网页使用")
                Text("这个平台没有公开 API。点下面的按钮，用内置浏览器直接打开它的网页版。")
                    .font(.system(size: 12.5))
                    .foregroundColor(Ink.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    openURL(provider.homepage)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "safari")
                        Text("打开网页")
                    }
                }
                .buttonStyle(InkGhostButtonStyle())
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var linksCard: some View {
        InkCard {
            VStack(spacing: 12) {
                LinkRow(symbol: "house", title: "平台首页", subtitle: provider.homepage) {
                    openURL(provider.homepage)
                }
                if !provider.docs.isEmpty {
                    Divider().overlay(Ink.hairline)
                    LinkRow(symbol: "book", title: "官方文档", subtitle: provider.docs) {
                        openURL(provider.docs)
                    }
                }
                if provider.isCustom {
                    Divider().overlay(Ink.hairline)
                    LinkRow(symbol: "trash", title: "删除这个自定义平台", subtitle: "连同它的模型一起移除") {
                        confirmDelete = true
                    }
                }
            }
        }
    }

    // MARK: - 动作

    private func placeholderHint(_ token: String) -> String {
        switch token {
        case "account_id": return "Cloudflare 账号 ID（32 位十六进制）"
        default: return "填写 \(token)"
        }
    }

    private func bindingForBaseVariable(_ token: String) -> Binding<String> {
        Binding(
            get: { baseVarInputs[token] ?? "" },
            set: { newValue in
                baseVarInputs[token] = newValue
                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                UserDefaults.standard.set(trimmed, forKey: "freellm.basevar.\(provider.slug).\(token)")
                probe = nil
            }
        )
    }

    private func loadBaseVariables() {
        var values: [String: String] = [:]
        for token in provider.basePlaceholders {
            values[token] = UserDefaults.standard.string(forKey: "freellm.basevar.\(provider.slug).\(token)") ?? ""
        }
        baseVarInputs = values
    }

    private func saveKey() {
        let value = keyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if keys.save(value, for: provider.slug) {
            keyInput = ""
            withAnimation { toast = "已保存 \(provider.nameZh) 的 Key" }
            probe = nil
        } else {
            withAnimation { toast = "保存失败，请重试" }
        }
        dismissToastLater()
    }

    private func runProbe() {
        let typed = keyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = typed.isEmpty ? keys.key(for: provider.slug) : typed
        probing = true
        probe = nil
        Task { @MainActor in
            let result = await ConnectionTester.probe(provider: provider, key: key)
            probe = result
            probing = false
        }
    }

    private func openChat(modelID: String, name: String) {
        let trimmed = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            withAnimation { toast = "先填一个模型 ID" }
            dismissToastLater()
            return
        }
        chatChannel = ChatChannel(provider: provider, apiModel: trimmed, modelName: name)
    }

    private func openURL(_ string: String) {
        guard let url = URL(string: string) else { return }
        safariItem = IdentifiedURL(url: url)
    }

    private func copy(_ text: String, _ message: String) {
        UIPasteboard.general.string = text
        withAnimation { toast = message }
        dismissToastLater()
    }

    private func dismissToastLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { toast = nil }
        }
    }
}
