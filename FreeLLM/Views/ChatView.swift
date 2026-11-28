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
                        newChat()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .disabled(messages.isEmpty)
                    .accessibilityLabel("新对话")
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
            .overlay(alignment: .bottom) {
                if let toast = toast {
                    InkToast(text: toast).padding(.bottom, 80)
                }
            }
        }
        .onAppear {
            if channel == nil {
                channel = channelSections.first?.channels.first
            }
        }
    }

    // MARK: - 通道

    private var channelSections: [ChannelSection] {
        var sections: [ChannelSection] = []
        var anonymous: [ChatChannel] = []
        if let pollinations = directory.provider(slug: "pollinations") {
            anonymous.append(ChatChannel(provider: pollinations, apiModel: "openai", modelName: "匿名文本"))
        }
        if let zen = directory.provider(slug: "opencode") {
            anonymous.append(ChatChannel(provider: zen, apiModel: "big-pickle", modelName: "Big Pickle"))
        }
        if !anonymous.isEmpty {
            sections.append(ChannelSection(title: "免密钥直连", note: "不用注册、不用填 Key，直接说话。", channels: anonymous))
        }

        var keyed: [ChatChannel] = []
        for provider in directory.doc.providers {
            guard provider.hasAPI, provider.supportsChat, provider.slug != "pollinations" else { continue }
            guard keys.has(provider.slug) else { continue }
            let models = directory.chatModels(of: provider.slug)
            for model in models {
                guard let apiModel = model.apiModel else { continue }
                keyed.append(ChatChannel(provider: provider, apiModel: apiModel, modelName: model.name))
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
        ["duckai", "arena", "zai", "bai", "freeai"].compactMap { directory.provider(slug: $0) }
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
                } else if message.image == nil {
                    ProgressView().scaleEffect(0.8)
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
                    .accessibilityLabel("停止")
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
    }

    private func newChat() {
        stopStreaming()
        messages.removeAll()
        imageMode = false
    }

    private func buildTurns() -> [ChatTurn] {
        var turns: [ChatTurn] = [
            ChatTurn(role: "system", content: "你是简洁可靠的中文助手，默认用简体中文回答；不确定的事情直说。")
        ]
        let history = messages.filter { !$0.isError && !$0.text.isEmpty && $0.image == nil }.suffix(12)
        for message in history {
            turns.append(ChatTurn(role: message.isUser ? "user" : "assistant", content: message.text))
        }
        return turns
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
