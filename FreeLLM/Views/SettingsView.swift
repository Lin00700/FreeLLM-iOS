import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var directory: DirectoryStore
    @EnvironmentObject private var keys: KeychainStore
    @AppStorage("themeMode") private var themeModeRaw = ThemeMode.system.rawValue
    @State private var safariItem: IdentifiedURL?
    @State private var toast: String?

    private var themeBinding: Binding<ThemeMode> {
        Binding(
            get: { ThemeMode(rawValue: themeModeRaw) ?? .system },
            set: { themeModeRaw = $0.rawValue }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        InkHeader(title: "设置", subtitle: "水墨双主题 · 数据可离线", seal: "墨")

                        appearanceCard
                        dataCard
                        keyCard
                        aboutCard
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 32)
                }
            }
            .navigationBarHidden(true)
            .sheet(item: $safariItem) { item in
                SafariView(url: item.url).ignoresSafeArea()
            }
            .overlay(alignment: .bottom) {
                if let toast = toast {
                    InkToast(text: toast).padding(.bottom, 20)
                }
            }
        }
    }

    private var appearanceCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 12) {
                InkSectionLabel(text: "外观")
                Picker("外观", selection: themeBinding) {
                    ForEach(ThemeMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Text("宣纸是浅色底，墨夜是深色底；跟随系统会随手机的深色模式切换。")
                    .font(.system(size: 10.5))
                    .foregroundColor(Ink.inkFaint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var dataCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    InkSectionLabel(text: "目录数据")
                    Spacer()
                    Text("\(directory.doc.models.count) 条 · \(directory.doc.providers.count) 平台")
                        .font(.system(size: 10.5))
                        .foregroundColor(Ink.inkFaint)
                }
                Text("内置的是 2026-11-28 从 hackllm.biz/freellm 抓下来的全量目录；联网同步会拉取最新的 catalog.js 与额度说明，失败时继续用本地这一份。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Ink.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        Task {
                            await directory.sync()
                            if let error = directory.syncError {
                                showToast(error)
                            } else {
                                showToast("已同步到最新目录")
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if directory.syncing {
                                ProgressView().scaleEffect(0.6)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(directory.syncing ? "同步中…" : "立即同步")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundColor(Ink.indigo)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Ink.indigo.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    .disabled(directory.syncing)

                    Button {
                        directory.restoreBundled()
                        showToast("已恢复内置目录")
                    } label: {
                        Text("恢复内置")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Ink.inkSoft)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Ink.ink.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("数据时间：\(directory.fetchedText)")
                    if let last = directory.lastSync {
                        Text("上次同步：\(DirectoryStore.dateString(last))")
                    }
                    if let error = directory.syncError {
                        Text(error).foregroundColor(Ink.cinnabar)
                    }
                }
                .font(.system(size: 10.5))
                .foregroundColor(Ink.inkFaint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var keyCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    InkSectionLabel(text: "我的密钥")
                    Spacer()
                    Text("\(keys.savedSlugs.count) 个")
                        .font(.system(size: 10.5))
                        .foregroundColor(Ink.inkFaint)
                }
                Text("所有 API Key 都用系统 Keychain 存在本机（仅本机、解锁后可用），不会上传到任何服务器，也不会出现在备份导出里。删除在「密钥」页各平台的详情里。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Ink.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var aboutCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 12) {
                InkSectionLabel(text: "关于")
                HStack {
                    Text("免费LLM")
                        .font(Ink.serif(16, .semibold))
                        .foregroundColor(Ink.ink)
                    Spacer()
                    Text("1.0.0 (1)")
                        .font(Ink.mono(11))
                        .foregroundColor(Ink.inkFaint)
                }
                Text("把散落在 18 个平台的免费模型收进一个原生 App：可筛选、可看额度、能直接试聊和测 Key。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Ink.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)

                Divider().overlay(Ink.hairline)
                LinkRow(symbol: "globe", title: "数据来源", subtitle: "hackllm.biz/freellm") {
                    open("https://www.hackllm.biz/freellm")
                }
                Divider().overlay(Ink.hairline)
                LinkRow(symbol: "curlybraces", title: "免费模型收录", subtitle: "freellm.sh") {
                    open("https://freellm.sh/")
                }
                Divider().overlay(Ink.hairline)
                LinkRow(symbol: "exclamationmark.bubble", title: "使用提醒", subtitle: "免费额度以服务商为准") {
                    showToast("目录只做索引；额度、条款与可用性由各平台决定。")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        safariItem = IdentifiedURL(url: url)
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { toast = nil }
        }
    }
}
