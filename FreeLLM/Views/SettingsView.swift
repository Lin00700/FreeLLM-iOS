import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var directory: DirectoryStore
    @EnvironmentObject private var keys: KeychainStore
    @AppStorage("themeMode") private var themeModeRaw = ThemeMode.system.rawValue
    @State private var safariItem: IdentifiedURL?
    @State private var toast: String?
    @State private var showAdd = false
    @State private var showImport = false
    @State private var showManage = false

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
                        customCard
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
            .sheet(isPresented: $showAdd) {
                CustomEntryView { message in showToast(message) }
            }
            .sheet(isPresented: $showImport) {
                CustomImportView { message in showToast(message) }
            }
            .sheet(isPresented: $showManage) {
                CustomManageView()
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
                Text("内置 hackllm.biz/freellm 的全量目录，另加核实过的国内外免费平台。联网同步只更新原目录那部分，扩充条目和你自己添加的条目都会保留。")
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

    private var customCard: some View {
        InkCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    InkSectionLabel(text: "自定义 AI")
                    Spacer()
                    Text(directory.customCountsText)
                        .font(.system(size: 10.5))
                        .foregroundColor(Ink.inkFaint)
                }
                Text("把清单里看到、但还没收录的免费 AI 加进来：填一条，或粘贴 JSON 一次导入。自定义条目不会被联网同步冲掉。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Ink.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        showAdd = true
                    } label: {
                        Text("添加")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Ink.cinnabar)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Ink.cinnabar.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    Button {
                        showImport = true
                    } label: {
                        Text("批量导入")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Ink.indigo)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Ink.indigo.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    Button {
                        showManage = true
                    } label: {
                        Text("管理（\(directory.customProviders.count + directory.customModels.count)）")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Ink.inkSoft)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Ink.ink.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                if let error = directory.customError {
                    Text(error)
                        .font(.system(size: 10.5))
                        .foregroundColor(Ink.cinnabar)
                }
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
                Text("把散落在 \(directory.doc.providers.count) 个平台的免费模型收进一个原生 App：可筛选、可看额度、能直接试聊和测 Key。")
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
