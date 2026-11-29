import SwiftUI
import UIKit

// MARK: - 添加一条自定义 AI

struct CustomEntryView: View {
    var onDone: (String) -> Void

    @EnvironmentObject private var directory: DirectoryStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft = CustomEntryDraft()
    @State private var errorText: String?

    private let allModalities: [(key: String, label: String, symbol: String)] = [
        ("text", "文本", "text.bubble"),
        ("code", "代码", "chevron.left.forwardslash.chevron.right"),
        ("image", "图像", "photo"),
        ("audio", "音频", "waveform"),
        ("video", "视频", "video"),
        ("embedding", "嵌入", "square.grid.3x3")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("把你在别处发现的免费 AI 填进来：平台、模型、额度。保存后会出现在目录、密钥台和试聊通道里。")
                            .font(.system(size: 12))
                            .foregroundColor(Ink.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)

                        InkCard {
                            VStack(alignment: .leading, spacing: 12) {
                                InkSectionLabel(text: "基本信息")
                                labeledField("平台名称", placeholder: "例如 我的免费平台", text: $draft.providerName)
                                labeledField("模型名称", placeholder: "例如 Qwen3-8B", text: $draft.modelName)
                                labeledField("官网 / 网页链接", placeholder: "https://example.com（可留空）", text: $draft.homepage, keyboard: .URL)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        InkCard {
                            VStack(alignment: .leading, spacing: 12) {
                                InkSectionLabel(text: "接口（OpenAI 兼容）")
                                labeledField("Base URL", placeholder: "https://api.example.com/v1", text: $draft.apiBase, keyboard: .URL)
                                labeledField("模型 ID", placeholder: "例如 example-model-id", text: $draft.apiModel)
                                Toggle(isOn: $draft.isWebOnly) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("仅网页入口")
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(Ink.ink)
                                        Text("没有公开 API，点开用内置浏览器")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(Ink.inkFaint)
                                    }
                                }
                                .tint(Ink.cinnabar)
                                if !draft.isWebOnly {
                                    Toggle(isOn: $draft.needsKey) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("需要 API Key")
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundColor(Ink.ink)
                                            Text("关掉就是免密钥直连")
                                                .font(.system(size: 10.5))
                                                .foregroundColor(Ink.inkFaint)
                                        }
                                    }
                                    .tint(Ink.cinnabar)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        InkCard {
                            VStack(alignment: .leading, spacing: 12) {
                                InkSectionLabel(text: "模态与额度")
                                WrapStack(spacing: 8, lineSpacing: 8) {
                                    ForEach(allModalities, id: \.key) { item in
                                        Button {
                                            if draft.modalities.contains(item.key) {
                                                if draft.modalities.count > 1 { draft.modalities.remove(item.key) }
                                            } else {
                                                draft.modalities.insert(item.key)
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: item.symbol)
                                                    .font(.system(size: 10, weight: .semibold))
                                                Text(item.label)
                                                    .font(.system(size: 12, weight: .medium))
                                            }
                                            .foregroundColor(draft.modalities.contains(item.key) ? Ink.cinnabar : Ink.inkSoft)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .background(Capsule().fill(draft.modalities.contains(item.key) ? Ink.cinnabar.opacity(0.12) : Ink.surface))
                                            .overlay(Capsule().stroke(draft.modalities.contains(item.key) ? Ink.cinnabar.opacity(0.35) : Ink.hairline, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("额度说明（中文）")
                                        .font(.system(size: 11))
                                        .foregroundColor(Ink.inkFaint)
                                    TextEditor(text: $draft.quotaNote)
                                        .font(.system(size: 13))
                                        .foregroundColor(Ink.ink)
                                        .scrollContentBackground(.hidden)
                                        .frame(minHeight: 76)
                                        .padding(8)
                                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.surface))
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Ink.hairline, lineWidth: 1))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let errorText = errorText {
                            Text(errorText)
                                .font(.system(size: 12))
                                .foregroundColor(Ink.cinnabar)
                        }

                        Button {
                            save()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.seal")
                                Text("保存到我的目录")
                            }
                        }
                        .buttonStyle(InkPrimaryButtonStyle())
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("添加自定义 AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Ink.inkSoft)
                }
            }
        }
    }

    private func labeledField(_ label: String, placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Ink.inkFaint)
            TextField(placeholder, text: text)
                .font(.system(size: 13))
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .keyboardType(keyboard)
                .inkField()
        }
    }

    private func save() {
        do {
            let added = try directory.addCustom(draft)
            onDone("已添加「\(added.provider.nameZh) · \(added.model.name)」")
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: - JSON 批量导入

struct CustomImportView: View {
    var onDone: (String) -> Void

    @EnvironmentObject private var directory: DirectoryStore
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var message: String?
    @State private var errorText: String?
    @State private var plan: CustomImportPlan?

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("粘贴 JSON 清单，一次导入多个平台或模型。兼容单条对象、数组，以及带 providers / models 的对象。")
                            .font(.system(size: 12))
                            .foregroundColor(Ink.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 10) {
                            Button {
                                text = CustomCatalog.template
                                plan = nil
                                errorText = nil
                                message = "已填入模板，改完再点导入"
                            } label: {
                                Label("填入模板", systemImage: "doc.text")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(Ink.indigo)
                            }
                            .buttonStyle(InkGhostButtonStyle())

                            Button {
                                if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                                    text = pasted
                                    plan = nil
                                    errorText = nil
                                    message = "已从剪贴板粘贴"
                                } else {
                                    errorText = "剪贴板是空的"
                                }
                            } label: {
                                Label("粘贴", systemImage: "doc.on.clipboard")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(Ink.indigo)
                            }
                            .buttonStyle(InkGhostButtonStyle())
                            Spacer()
                        }

                        ZStack(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("在这里粘贴 JSON…")
                                    .font(Ink.mono(12))
                                    .foregroundColor(Ink.inkFaint)
                                    .padding(12)
                            }
                            TextEditor(text: $text)
                                .font(Ink.mono(12))
                                .foregroundColor(Ink.ink)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 260)
                                .padding(6)
                                .onChange(of: text) { _ in
                                    plan = nil
                                    errorText = nil
                                }
                        }
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Ink.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Ink.hairline, lineWidth: 1))

                        if let plan = plan {
                            InkCard {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(plan.summary)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(Ink.ink)
                                    ForEach(Array(plan.warnings.prefix(5)), id: \.self) { warning in
                                        Text("· \(warning)")
                                            .font(.system(size: 11))
                                            .foregroundColor(Ink.gold)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                        if let errorText = errorText {
                            Text(errorText)
                                .font(.system(size: 12))
                                .foregroundColor(Ink.cinnabar)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let message = message {
                            Text(message)
                                .font(.system(size: 12))
                                .foregroundColor(Ink.moss)
                        }

                        HStack(spacing: 10) {
                            Button {
                                preview()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "magnifyingglass")
                                    Text("先预览")
                                }
                            }
                            .buttonStyle(InkGhostButtonStyle())
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button {
                                importNow()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "square.and.arrow.down.on.square")
                                    Text("导入")
                                }
                            }
                            .buttonStyle(InkPrimaryButtonStyle())
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("批量导入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Ink.inkSoft)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        UIPasteboard.general.string = directory.customExportText
                        message = "已复制你现有的自定义条目"
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(!directory.hasCustomEntries)
                    .accessibilityLabel("复制现有自定义条目")
                }
            }
        }
    }

    private func preview() {
        do {
            plan = try CustomCatalog.parseImport(
                text: text,
                existingProviders: directory.doc.providers,
                existingModelIDs: Set(directory.doc.models.map { $0.id })
            )
            errorText = nil
            message = nil
        } catch {
            plan = nil
            errorText = error.localizedDescription
        }
    }

    private func importNow() {
        do {
            let result = try directory.importCustomJSON(text)
            onDone(result.summary.replacingOccurrences(of: "将导入", with: "已导入"))
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: - 管理自定义条目

struct CustomManageView: View {
    @EnvironmentObject private var directory: DirectoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !directory.hasCustomEntries {
                            InkEmptyMark(symbol: "tray", text: "还没有自定义条目\n在目录页点「添加自定义 AI」或在设置里批量导入")
                                .frame(maxWidth: .infinity)
                                .padding(.top, 50)
                        } else {
                            ForEach(directory.customProviders) { provider in
                                InkCard {
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack(spacing: 8) {
                                            Text(provider.nameZh)
                                                .font(Ink.serif(16, .semibold))
                                                .foregroundColor(Ink.ink)
                                            Spacer()
                                            Button {
                                                directory.deleteCustomProvider(slug: provider.slug)
                                                showToast("已删除「\(provider.nameZh)」")
                                            } label: {
                                                Image(systemName: "trash")
                                                    .font(.system(size: 12))
                                                    .foregroundColor(Ink.cinnabar)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        if !provider.apiBase.isEmpty {
                                            Text(provider.apiBase)
                                                .font(Ink.mono(10))
                                                .foregroundColor(Ink.inkFaint)
                                                .lineLimit(2)
                                        }
                                        ForEach(directory.customModels.filter { $0.providerSlug == provider.slug }) { model in
                                            HStack(spacing: 8) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(model.name)
                                                        .font(.system(size: 13, weight: .medium))
                                                        .foregroundColor(Ink.ink)
                                                    Text(model.apiModel ?? model.descZh)
                                                        .font(Ink.mono(10))
                                                        .foregroundColor(Ink.inkFaint)
                                                        .lineLimit(1)
                                                }
                                                Spacer(minLength: 4)
                                                Button {
                                                    directory.deleteCustomModel(id: model.id)
                                                    showToast("已删除「\(model.name)」")
                                                } label: {
                                                    Image(systemName: "xmark.circle")
                                                        .font(.system(size: 13))
                                                        .foregroundColor(Ink.inkFaint)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .padding(.vertical, 2)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }

                            Button {
                                UIPasteboard.general.string = directory.customExportText
                                showToast("已复制全部自定义条目 JSON")
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.on.doc")
                                    Text("复制全部为 JSON")
                                }
                            }
                            .buttonStyle(InkGhostButtonStyle())
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("我的自定义 AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundColor(Ink.inkSoft)
                }
            }
            .overlay(alignment: .bottom) {
                if let toast = toast {
                    InkToast(text: toast).padding(.bottom, 20)
                }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { toast = nil }
        }
    }
}
