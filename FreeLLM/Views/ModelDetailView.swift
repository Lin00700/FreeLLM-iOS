import SwiftUI
import UIKit

struct ModelDetailView: View {
    let model: FreeModel
    @EnvironmentObject private var directory: DirectoryStore
    @EnvironmentObject private var favorites: FavoritesStore
    @State private var safariItem: IdentifiedURL?
    @State private var toast: String?
    @State private var chatChannel: ChatChannel?

    private var provider: ProviderInfo? { directory.provider(slug: model.providerSlug) }

    private var chatModelID: String? {
        if let id = model.apiModel, !id.isEmpty { return id }
        return directory.chatModels(of: model.providerSlug).first?.apiModel
    }

    private var imageOnly: Bool {
        !model.isChatCapable && model.types.contains("image")
    }

    private var canOpenChat: Bool {
        guard let provider = provider, provider.supportsChat else { return false }
        if imageOnly { return provider.supportsImage && provider.slug == "pollinations" }
        return chatModelID != nil
    }

    var body: some View {
        ZStack {
            PaperBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    headline
                    quotaCard
                    tagsCard
                    if model.mayTrain { trainingNotice }
                    interfaceCard
                    linksCard
                    actionBar
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $safariItem) { item in
            SafariView(url: item.url).ignoresSafeArea()
        }
        .sheet(item: $chatChannel) { channel in
            ChatView(initialChannel: channel, isModal: true, initialImageMode: imageOnly)
        }
        .overlay(alignment: .bottom) {
            if let toast = toast {
                InkToast(text: toast).padding(.bottom, 20)
            }
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.name)
                        .font(Ink.serif(24, .semibold))
                        .foregroundColor(Ink.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(model.provider)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Ink.inkFaint)
                }
                Spacer(minLength: 10)
                Button {
                    favorites.toggle(model.id)
                    withAnimation {
                        toast = favorites.contains(model.id) ? "已收藏，目录里会排在最上面" : "已取消收藏"
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        withAnimation { toast = nil }
                    }
                } label: {
                    Image(systemName: favorites.contains(model.id) ? "star.fill" : "star")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(favorites.contains(model.id) ? Ink.gold : Ink.inkFaint)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Ink.surface))
                        .overlay(Circle().stroke(Ink.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(favorites.contains(model.id) ? "取消收藏" : "收藏")
                InkSeal(text: "免", size: 38)
            }
            HStack(spacing: 10) {
                StatusDot(text: model.isDegraded ? "可用性受限" : "正常可用",
                          tint: model.isDegraded ? Ink.gold : Ink.moss)
                Text("收录于 \(model.addedDateText)")
                    .font(.system(size: 11))
                    .foregroundColor(Ink.inkFaint)
            }
        }
    }

    private var quotaCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 8) {
                InkSectionLabel(text: "免费额度")
                Text(model.descZh)
                    .font(.system(size: 14))
                    .foregroundColor(Ink.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !model.descEn.isEmpty {
                    Text(model.descEn)
                        .font(.system(size: 11))
                        .foregroundColor(Ink.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tagsCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    InkSectionLabel(text: "模态")
                    WrapStack(spacing: 6, lineSpacing: 6) {
                        ForEach(model.types, id: \.self) { type in
                            InkTag(text: CatalogLabels.type(type), tint: Ink.indigo)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    InkSectionLabel(text: "访问门槛")
                    WrapStack(spacing: 6, lineSpacing: 6) {
                        ForEach(model.access, id: \.self) { item in
                            InkTag(text: CatalogLabels.access(item),
                                   tint: item == "data-training" ? Ink.cinnabar : (item == "card-required" ? Ink.gold : Ink.moss))
                        }
                    }
                }
                if let context = model.context {
                    HStack(spacing: 6) {
                        InkSectionLabel(text: "上下文")
                        Text(context)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Ink.ink)
                        Spacer()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var trainingNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14))
                .foregroundColor(Ink.cinnabar)
            VStack(alignment: .leading, spacing: 3) {
                Text("数据可能用于训练")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Ink.ink)
                Text("这个入口的条款说明使用数据可能被用来改进模型，别发密码、证件或工作机密。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Ink.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Ink.cinnabar.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Ink.cinnabar.opacity(0.22), lineWidth: 1)
        )
    }

    private var interfaceCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 12) {
                InkSectionLabel(text: "接口")
                if let provider = provider {
                    if provider.hasAPI {
                        CopyRow(label: "Base URL", value: provider.apiBase) {
                            copy(provider.apiBase, "已复制 Base URL")
                        }
                        CopyRow(label: "对话端点", value: provider.chatEndpointText) {
                            copy(provider.chatEndpointText, "已复制对话端点")
                        }
                        if let modelID = model.apiModel {
                            CopyRow(label: "模型 ID", value: modelID) {
                                copy(modelID, "已复制模型 ID")
                            }
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "lock.shield")
                                .font(.system(size: 11))
                            Text(provider.auth == "none" ? "无需密钥，直接请求" :
                                    (provider.auth == "optional" ? "可匿名直连，也可填自己的 Key" : "需要自己的 API Key，存于本机 Keychain"))
                                .font(.system(size: 11))
                        }
                        .foregroundColor(Ink.inkFaint)
                    } else {
                        Text("这个平台只在网页里使用，没有公开 API。点下面的按钮用内置浏览器打开。")
                            .font(.system(size: 12))
                            .foregroundColor(Ink.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var linksCard: some View {
        InkCard {
            VStack(spacing: 12) {
                LinkRow(symbol: "safari", title: "打开服务页面", subtitle: model.url) {
                    open(model.urlValue)
                }
                if let docs = provider?.docsURL {
                    Divider().overlay(Ink.hairline)
                    LinkRow(symbol: "book", title: "查看官方文档", subtitle: docs.absoluteString) {
                        safariItem = IdentifiedURL(url: docs)
                    }
                }
                if let home = provider?.homepageURL, home.absoluteString != model.url {
                    Divider().overlay(Ink.hairline)
                    LinkRow(symbol: "house", title: "平台首页", subtitle: home.absoluteString) {
                        safariItem = IdentifiedURL(url: home)
                    }
                }
                Divider().overlay(Ink.hairline)
                LinkRow(symbol: "doc.on.doc", title: "复制入口链接", subtitle: "分享或存到备忘录") {
                    copy(model.url, "已复制入口链接")
                }
            }
        }
    }

    @ViewBuilder
    private var actionBar: some View {
        VStack(spacing: 10) {
            if let provider = provider, canOpenChat, let modelID = chatModelID {
                Button {
                    chatChannel = ChatChannel(provider: provider, apiModel: modelID, modelName: model.name)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: imageOnly ? "photo" : "bubble.left.and.text.bubble.right")
                        Text(imageOnly ? "用它生图" : "用它试聊")
                    }
                }
                .buttonStyle(InkPrimaryButtonStyle())
            }
            if model.urlValue != nil {
                Button {
                    open(model.urlValue)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "safari")
                        Text("在浏览器打开")
                    }
                }
                .buttonStyle(InkGhostButtonStyle())
            }
            if model.isCustom {
                Button {
                    directory.deleteCustomModel(id: model.id)
                    favorites.remove(model.id)
                    toast = "已删除这条自定义模型"
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                        Text("删除这条自定义模型")
                    }
                    .foregroundColor(Ink.cinnabar)
                }
                .buttonStyle(InkGhostButtonStyle())
            }
        }
        .padding(.top, 4)
    }

    private func open(_ url: URL?) {
        guard let url = url else { return }
        safariItem = IdentifiedURL(url: url)
    }

    private func copy(_ text: String, _ message: String) {
        UIPasteboard.general.string = text
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { toast = nil }
        }
    }
}
