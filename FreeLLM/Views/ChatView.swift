import SwiftUI
import UIKit

struct ChatMessage: Identifiable {
    let id: UUID
    var isUser: Bool
    var text: String
    var image: UIImage?
    var isError: Bool

    init(id: UUID = UUID(), isUser: Bool, text: String, image: UIImage? = nil, isError: Bool = false) {
        self.id = id
        self.isUser = isUser
        self.text = text
        self.image = image
        self.isError = isError
    }
}

struct ChatView: View {
    var initialChannel: ChatChannel?
    var isModal: Bool = false
    var initialImageMode: Bool = false

    @EnvironmentObject private var directory: DirectoryStore
    @EnvironmentObject private var keys: KeychainStore
    @EnvironmentObject private var favorites: FavoritesStore
    @Environment(\.dismiss) private var dismiss

    @State private var channel: ChatChannel?
    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var isStreaming = false
    @State private var streamTask: Task<Void, Never>?
    @State private var showChannelPicker = false
    @State private var imageMode = false
    @State private var safariItem: IdentifiedURL?
    @State private var toast: String?
    @State private var scrollTick = 0
    @State private var showPromptSheet = false
    @State private var shareText: ShareText?
    @AppStorage("chatPromptPreset") private var presetRaw = PromptPreset.assistant.rawValue
    @AppStorage("chatCustomPrompt") private var customPrompt = ""

    init(initialChannel: ChatChannel? = nil, isModal: Bool = false, initialImageMode: Bool = false) {
        self.initialChannel = initialChannel
        self.isModal = isModal
        self.initialImageMode = initialImageMode
        _channel = State(initialValue: initialChannel)
        _imageMode = State(initialValue: initialImageMode)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                VStack(spacing: 0) {
                    transcript
                    composer
                }
            }
            .navigationTitle(channel?.title ?? "试聊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarLeading) {
                    if isModal {
                        Button("关闭") { dismiss() }
                            .foregroundColor(Ink.inkSoft)
                    }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        showChannelPicker = true
                    } label: {
                        Image(systemName: "arrow.triangle.swap")
                    }
                    .accessibilityLabel("换通道")
                    if canGenerateImage {
                        Button {
                            imageMode.toggle()
                        } label: {
                            Image(systemName: imageMode ? "text.bubble" : "photo")
                        }
                        .accessibilityLabel(imageMode ? "切回文字对话" : "切换生图")
                    }
                    Button {
                        showPromptSheet = true
                    } label: {
                        Image(systemName: "text.badge.checkmark")
                    }
                    .accessibilityLabel("系统提示词")
                    Menu {
                        Button {
                            copyMarkdown()
                        } label: {
                            Label("复制对话 Markdown", systemImage: "doc.on.doc")
                        }
                        Button {
                            shareText = ShareText(text: markdownText)
                        } label: {
                            Label("分享为 Markdown", systemImage: "square.and.arrow.up")
                        }
                        .disabled(messages.isEmpty)
                        Divider()
                        Button(role: .destructive) {
                            newChat()
                        } label: {
                            Label("清空当前对话", systemImage: "trash")
                        }
                        .disabled(messages.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("更多")
                }
            }
            .sheet(isPresented: $showChannelPicker) {
                ChannelPickerView(sections: channelSections) { picked in
                    channel = picked
                    messages.removeAll()
                    imageMode = false
                    showChannelPicker = false
                }
            }
            .sheet(item: $safariItem) { item in
                SafariView(url: item.url).ignoresSafeArea()
            }
            .sheet(isPresented: $showPromptSheet) {
                PromptPresetSheet(presetRaw: $presetRaw, customPrompt: $customPrompt)
            }
            .sheet(item: $shareText) { item in
                ShareSheetView(items: [item.text])
            }
            .overlay(alignment: .bottom) {
                if let toast = toast {
                    InkToast(text: toast).padding(.bottom, 80)
                }
            }
        }
        .onAppear {
            if channel == nil {
                let sections = channelSections
                channel = sections.first(where: { $0.title == "免密钥直连" })?.channels.first
                    ?? sections.first?.channels.first
            }
        }
    }

    // MARK: - 通道

    private var channelSections: [ChannelSection] {
        var sections: [ChannelSection] = []
        var seen = Set<String>()
        var favoritesList: [ChatChannel] = []
        for model in directory.doc.models where favorites.contains(model.id) {
            guard let provider = directory.provider(slug: model.providerSlug),
                  provider.hasAPI, provider.supportsChat,
                  let apiModel = model.apiModel else { continue }
            let channel = ChatChannel(provider: provider, apiModel: apiModel, modelName: model.name)
            guard !seen.contains(channel.id) else { continue }
            seen.insert(channel.id)
            favoritesList.append(channel)
        }
        if !favoritesList.isEmpty {
            sections.append(ChannelSection(title: "收藏置顶",
                                           note: "你星标过的模型，直接排在最前面。",
                                           channels: favoritesList))
        }

        var anonymous: [ChatChannel] = []
        if let pollinations = directory.provider(slug: "pollinations") {
            let channel = ChatChannel(provider: pollinations, apiModel: "openai", modelName: "匿名文本")
            if !seen.contains(channel.id) {
                seen.insert(channel.id)
                anonymous.append(channel)
            }
        }
        if let zen = directory.provider(slug: "opencode") {
            let channel = ChatChannel(provider: zen, apiModel: "big-pickle", modelName: "Big Pickle")
            if !seen.contains(channel.id) {
                seen.insert(channel.id)
                anonymous.append(channel)
            }
        }
        for provider in directory.doc.providers
            where provider.hasAPI && provider.supportsChat && provider.auth != "required" && provider.slug != "pollinations" {
            for model in directory.chatModels(of: provider.slug) {
                guard let apiModel = model.apiModel else { continue }
                let channel = ChatChannel(provider: provider, apiModel: apiModel, modelName: model.name)
                guard !seen.contains(channel.id) else { continue }
                seen.insert(channel.id)
                anonymous.append(channel)
            }
        }
        if !anonymous.isEmpty {
            sections.append(ChannelSection(title: "免密钥直连", note: "不用注册、不用填 Key，直接说话。", channels: anonymous))
        }

        var keyed: [ChatChannel] = []
        for provider in directory.doc.providers where provider.hasAPI && provider.supportsChat && provider.slug != "pollinations" {
            guard keys.has(provider.slug) else { continue }
            for model in directory.chatModels(of: provider.slug) {
                guard let apiModel = model.apiModel else { continue }
                let channel = ChatChannel(provider: provider, apiModel: apiModel, modelName: model.name)
                guard !seen.contains(channel.id) else { continue }
                seen.insert(channel.id)
                keyed.append(channel)
            }
        }
        if !keyed.isEmpty {
            sections.append(ChannelSection(title: "已存密钥", note: "用你自己的 API Key 直连各平台。", channels: keyed))
        }
        return sections
    }

    private var canGenerateImage: Bool {
        guard let channel = channel else { return false }
        return channel.provider.supportsImage && channel.provider.slug == "pollinations"
    }

    private var webChatProviders: [ProviderInfo] {
        directory.doc.providers.filter { $0.isWebOnly && $0.homepageURL != nil }
    }

    // MARK: - 对话区

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if messages.isEmpty {
                        intro
                    }
                    ForEach(messages) { message in
                        bubble(message).id(message.id)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: scrollTick) { _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    private var intro: some View {
        VStack(spacing: 14) {
            InkEmptyMark(symbol: "bubble.left.and.bubble.right", text: "选一个通道，直接和免费模型说话")
                .padding(.top, 30)
            if let channel = channel {
                VStack(spacing: 6) {
                    Text(channel.subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Ink.ink)
                    Text(channel.provider.noteZh)
                        .font(.system(size: 11.5))
                        .foregroundColor(Ink.inkFaint)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Ink.surface))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Ink.hairline, lineWidth: 1))
                .padding(.horizontal, 12)
            } else {
                Button("选择通道") { showChannelPicker = true }
                    .buttonStyle(InkGhostButtonStyle())
            }
            if !webChatProviders.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    InkSectionLabel(text: "网页渠道 · 内置浏览器直接打开")
                        .padding(.horizontal, 4)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(webChatProviders) { provider in
                                Button {
                                    if let url = provider.homepageURL {
                                        safariItem = IdentifiedURL(url: url)
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "safari")
                                            .font(.system(size: 10, weight: .semibold))
                                        Text(provider.nameZh)
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    .foregroundColor(Ink.indigo)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(Ink.indigo.opacity(0.10)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding(.top, 4)
            }
            Button {
                showPromptSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "text.badge.checkmark")
                        .font(.system(size: 10, weight: .semibold))
                    Text("提示词：\(currentPreset.title)")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(Ink.indigo)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(Ink.indigo.opacity(0.10)))
            }
            .buttonStyle(.plain)
            Text("免费接口有限速，回答可能慢一点；别在这里输入密码、证件号等隐私信息。")
                .font(.system(size: 10.5))
                .foregroundColor(Ink.inkFaint)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 34)
        }
        .frame(maxWidth: .infinity)
    }

    private func bubble(_ message: ChatMessage) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            if message.isUser { Spacer(minLength: 46) }
            VStack(alignment: .leading, spacing: 6) {
                if !message.isUser {
                    Text(channel?.modelName ?? "助手")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Ink.inkFaint)
                }
                if let image = message.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 250)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contextMenu {
                            Button {
                                saveToPhotos(image)
                            } label: {
                                Label("保存到相册", systemImage: "square.and.arrow.down")
                            }
                        }
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .font(.system(size: 14.5))
                        .foregroundColor(message.isUser ? Color(red: 0.98, green: 0.95, blue: 0.90) : Ink.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .contextMenu {
                            Button {
                                UIPasteboard.general.string = message.text
                                showToast("已复制这条回复")
                            } label: {
                                Label("复制这条回复", systemImage: "doc.on.doc")
                            }
                        }
                } else if message.image == nil {
                    ProgressView().scaleEffect(0.8)
                }
                if !message.isUser && !message.text.isEmpty && !isStreaming {
                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.string = message.text
                            showToast("已复制这条回复")
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.plain)
                        if message.isError {
                            Button {
                                showChannelPicker = true
                            } label: {
                                Label("切换可用通道", systemImage: "arrow.triangle.swap")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(message.isError ? Ink.cinnabar : Ink.inkFaint)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(background(for: message))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(message.isError ? Ink.cinnabar.opacity(0.5) : Color.clear, lineWidth: 1)
            )
            if !message.isUser { Spacer(minLength: 46) }
        }
    }

    private func background(for message: ChatMessage) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(message.isUser ? Ink.cinnabar.opacity(0.92) : Ink.surface)
    }

    // MARK: - 输入

    private var composer: some View {
        VStack(spacing: 8) {
            if imageMode {
                HStack(spacing: 5) {
                    Image(systemName: "photo.on.rectangle.angled")
                    Text("生图模式 · Pollinations 匿名出图，一张约十几秒")
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Ink.indigo)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(imageMode ? "描述画面，例如：雨后江南水乡，水墨风格" : "说点什么…",
                          text: $input, axis: .vertical)
                    .font(.system(size: 15))
                    .foregroundColor(Ink.ink)
                    .lineLimit(1...5)
                    .inkField()
                if isStreaming {
                    Button {
                        stopStreaming()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color(red: 0.98, green: 0.95, blue: 0.90))
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(Ink.ink.opacity(0.85)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("停止生成")
                } else {
                    Button {
                        send()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Color(red: 0.98, green: 0.95, blue: 0.90))
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Ink.inkFaint.opacity(0.5) : Ink.cinnabar))
                    }
                    .buttonStyle(.plain)
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("发送")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(Ink.paper.opacity(0.92))
        .overlay(alignment: .top) {
            Rectangle().fill(Ink.hairline).frame(height: 1)
        }
    }

    // MARK: - 发送

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }
        guard let channel = channel else {
            showChannelPicker = true
            return
        }
        input = ""

        if imageMode {
            generateImage(prompt: text, channel: channel)
            return
        }

        messages.append(ChatMessage(isUser: true, text: text))
        let placeholder = ChatMessage(isUser: false, text: "")
        messages.append(placeholder)
        isStreaming = true

        let turns = buildTurns()
        let apiKey = keys.effectiveKey(for: channel.provider)
        streamTask = Task { @MainActor in
            do {
                for try await delta in ChatService.shared.streamChat(channel: channel, turns: turns, apiKey: apiKey) {
                    if let index = messages.firstIndex(where: { $0.id == placeholder.id }) {
                        messages[index].text += delta
                        scrollTick += 1
                    }
                }
            } catch {
                if !Task.isCancelled, let index = messages.firstIndex(where: { $0.id == placeholder.id }) {
                    if messages[index].text.isEmpty {
                        messages[index].text = error.localizedDescription
                    } else {
                        messages[index].text += "\n\n[中断] \(error.localizedDescription)"
                    }
                    messages[index].isError = true
                }
            }
            isStreaming = false
            streamTask = nil
        }
    }

    private func generateImage(prompt: String, channel: ChatChannel) {
        messages.append(ChatMessage(isUser: true, text: prompt))
        let placeholder = ChatMessage(isUser: false, text: "")
        messages.append(placeholder)
        isStreaming = true
        streamTask = Task { @MainActor in
            do {
                let image = try await ChatService.shared.generateImage(prompt: prompt, provider: channel.provider)
                if let index = messages.firstIndex(where: { $0.id == placeholder.id }) {
                    messages[index].image = image
                    messages[index].text = ""
                }
            } catch {
                if let index = messages.firstIndex(where: { $0.id == placeholder.id }) {
                    messages[index].text = error.localizedDescription
                    messages[index].isError = true
                }
            }
            isStreaming = false
            streamTask = nil
            scrollTick += 1
        }
    }

    private func stopStreaming() {
        streamTask?.cancel()
        streamTask = nil
        isStreaming = false
        // 还没吐出内容的占位气泡直接收掉，别留一个永远转圈的空泡。
        if let last = messages.last, !last.isUser, last.text.isEmpty, last.image == nil {
            messages.removeLast()
        }
    }

    private func newChat() {
        stopStreaming()
        messages.removeAll()
        imageMode = false
    }

    private func buildTurns() -> [ChatTurn] {
        var turns: [ChatTurn] = [
            ChatTurn(role: "system", content: currentPreset.prompt(custom: customPrompt))
        ]
        let history = messages.filter { !$0.isError && !$0.text.isEmpty && $0.image == nil }.suffix(12)
        for message in history {
            turns.append(ChatTurn(role: message.isUser ? "user" : "assistant", content: message.text))
        }
        return turns
    }

    private var currentPreset: PromptPreset {
        PromptPreset(rawValue: presetRaw) ?? .assistant
    }

    private var markdownText: String {
        let title = channel?.title ?? "免费LLM 对话"
        var lines: [String] = ["# \(title)", ""]
        for message in messages where !message.text.isEmpty {
            let who = message.isUser ? "我" : (channel?.modelName ?? "助手")
            lines.append("**\(who)**")
            lines.append("")
            lines.append(message.text)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private func copyMarkdown() {
        guard !messages.isEmpty else { return }
        UIPasteboard.general.string = markdownText
        showToast("已复制对话 Markdown")
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { toast = nil }
        }
    }

    private func saveToPhotos(_ image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        withAnimation { toast = "已存到相册" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { toast = nil }
        }
    }
}

struct ChannelSection: Identifiable {
    let title: String
    let note: String
    let channels: [ChatChannel]
    var id: String { title }
}


struct ShareText: Identifiable {
    let text: String
    var id: String { text }
}

struct ShareSheetView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

enum PromptPreset: String, CaseIterable, Identifiable {
    case assistant
    case translate
    case coder
    case concise
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .assistant: return "默认助手"
        case .translate: return "中英互译"
        case .coder: return "代码专家"
        case .concise: return "精简总结"
        case .custom: return "自定义"
        }
    }

    var symbol: String {
        switch self {
        case .assistant: return "bubble.left.and.text.bubble.right"
        case .translate: return "character.book.closed"
        case .coder: return "chevron.left.forwardslash.chevron.right"
        case .concise: return "text.alignleft"
        case .custom: return "square.and.pencil"
        }
    }

    func prompt(custom: String) -> String {
        switch self {
        case .assistant:
            return "你是简洁可靠的中文助手，默认用简体中文回答；不确定的事情直说。"
        case .translate:
            return "你是中英互译助手。用户发中文就译成自然英文，发英文就译成简体中文；只给译文，除非用户要求解释。"
        case .coder:
            return "你是资深软件工程师。先给可运行的代码，再给必要说明；默认用简体中文，代码注释适量，指出潜在坑。"
        case .concise:
            return "你是精简总结助手。用简体中文分点回答，先给结论，尽量控制在 120 字以内，除非用户要求展开。"
        case .custom:
            let trimmed = custom.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "你是简洁可靠的中文助手，默认用简体中文回答。" : trimmed
        }
    }
}

struct PromptPresetSheet: View {
    @Binding var presetRaw: String
    @Binding var customPrompt: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("提示词决定助手的说话方式，不会上传到别处，只随每次请求发给当前通道。")
                            .font(.system(size: 11.5))
                            .foregroundColor(Ink.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(PromptPreset.allCases) { preset in
                            Button {
                                presetRaw = preset.rawValue
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: preset.symbol)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(Ink.indigo)
                                        .frame(width: 28, height: 28)
                                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.indigo.opacity(0.10)))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.title)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(Ink.ink)
                                        if preset != .custom {
                                            Text(preset.prompt(custom: ""))
                                                .font(.system(size: 10.5))
                                                .foregroundColor(Ink.inkFaint)
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    if presetRaw == preset.rawValue {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(Ink.cinnabar)
                                    }
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Ink.surface))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(presetRaw == preset.rawValue ? Ink.cinnabar.opacity(0.35) : Ink.hairline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        if presetRaw == PromptPreset.custom.rawValue {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("自定义提示词")
                                    .font(.system(size: 11))
                                    .foregroundColor(Ink.inkFaint)
                                TextEditor(text: $customPrompt)
                                    .font(.system(size: 13))
                                    .foregroundColor(Ink.ink)
                                    .scrollContentBackground(.hidden)
                                    .frame(minHeight: 130)
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Ink.hairline, lineWidth: 1))
                            }
                        }
                        Button {
                            dismiss()
                        } label: {
                            Text("完成")
                        }
                        .buttonStyle(InkPrimaryButtonStyle())
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("系统提示词")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
