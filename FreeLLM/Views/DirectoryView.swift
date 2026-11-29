import SwiftUI
import UIKit

struct ModelSection: Identifiable {
    let provider: ProviderInfo
    let models: [FreeModel]
    var id: String { provider.slug }
}

struct DirectoryView: View {
    @EnvironmentObject private var directory: DirectoryStore
    @EnvironmentObject private var favorites: FavoritesStore
    @State private var filter = DirectoryFilter()
    @State private var favoritesOnly = false
    @State private var toast: String?
    @State private var showAdd = false
    @State private var showImport = false

    private var sections: [ModelSection] {
        directory.doc.providers.compactMap { provider in
            let models = directory.doc.models.filter { model in
                model.providerSlug == provider.slug
                    && filter.matches(model)
                    && (!favoritesOnly || favorites.contains(model.id))
            }
            return models.isEmpty ? nil : ModelSection(provider: provider, models: models)
        }
    }

    private var matchCount: Int {
        sections.reduce(0) { $0 + $1.models.count }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        InkHeader(title: "免费 LLM 图鉴", subtitle: directory.countsText, seal: "免")
                        syncRow
                        customRow
                        searchField
                        filterBar
                        resultRow
                        if let error = directory.syncError {
                            Text(error)
                                .font(.system(size: 12))
                                .foregroundColor(Ink.cinnabar)
                                .padding(.horizontal, 4)
                        }
                        if sections.isEmpty {
                            InkEmptyMark(symbol: "text.magnifyingglass", text: "没有符合条件的入口\n换个关键词，或点「重置」看全部")
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 22) {
                                ForEach(sections) { section in
                                    providerSection(section)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showAdd) {
                CustomEntryView { message in showToast(message) }
            }
            .sheet(isPresented: $showImport) {
                CustomImportView { message in showToast(message) }
            }
            .overlay(alignment: .bottom) {
                if let toast = toast {
                    InkToast(text: toast)
                        .padding(.bottom, 18)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
    }

    // MARK: - 头部

    private var syncRow: some View {
        HStack(spacing: 10) {
            Button {
                Task { await directory.sync() }
            } label: {
                HStack(spacing: 5) {
                    if directory.syncing {
                        ProgressView().scaleEffect(0.7)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(directory.syncing ? "同步中…" : "联网同步")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(Ink.indigo)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Capsule().fill(Ink.indigo.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .disabled(directory.syncing)

            if let last = directory.lastSync {
                Text("上次同步 \(DirectoryStore.dateString(last))")
                    .font(.system(size: 11))
                    .foregroundColor(Ink.inkFaint)
            } else {
                Text("内置数据 \(directory.fetchedText)")
                    .font(.system(size: 11))
                    .foregroundColor(Ink.inkFaint)
            }
            Spacer(minLength: 0)
        }
    }

    private var customRow: some View {
        HStack(spacing: 10) {
            Button {
                showAdd = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                    Text("添加自定义 AI")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(Ink.cinnabar)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Capsule().fill(Ink.cinnabar.opacity(0.10)))
            }
            .buttonStyle(.plain)

            Button {
                showImport = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 11, weight: .semibold))
                    Text("批量导入")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(Ink.indigo)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Capsule().fill(Ink.indigo.opacity(0.10)))
            }
            .buttonStyle(.plain)

            if directory.hasCustomEntries {
                Text(directory.customCountsText)
                    .font(.system(size: 10.5))
                    .foregroundColor(Ink.inkFaint)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Ink.inkFaint)
            TextField("搜索模型、平台或标签", text: $filter.query)
                .font(.system(size: 14))
                .foregroundColor(Ink.ink)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .submitLabel(.search)
            if !filter.query.isEmpty {
                Button {
                    filter.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Ink.inkFaint)
                }
                .buttonStyle(.plain)
            }
        }
        .inkField()
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                modalityMenu
                accessMenu
                providerMenu
                favoritesChip
                if filter.isActive || favoritesOnly {
                    Button {
                        filter = DirectoryFilter()
                        favoritesOnly = false
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .bold))
                            Text("重置")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Ink.cinnabar)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Ink.cinnabar.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var modalityMenu: some View {
        Menu {
            Button {
                filter.modality = nil
            } label: {
                if filter.modality == nil {
                    Label("全部模态", systemImage: "checkmark")
                } else {
                    Text("全部模态")
                }
            }
            Divider()
            ForEach(CatalogLabels.typeOrder, id: \.self) { key in
                Button {
                    filter.modality = key
                } label: {
                    if filter.modality == key {
                        Label(CatalogLabels.type(key), systemImage: "checkmark")
                    } else {
                        Text(CatalogLabels.type(key))
                    }
                }
            }
        } label: {
            filterChip(title: filter.modality.map { CatalogLabels.type($0) } ?? "模态",
                       active: filter.modality != nil,
                       symbol: "square.on.square")
        }
    }

    private var accessMenu: some View {
        Menu {
            Button {
                filter.access = nil
            } label: {
                if filter.access == nil {
                    Label("全部门槛", systemImage: "checkmark")
                } else {
                    Text("全部门槛")
                }
            }
            Divider()
            ForEach(CatalogLabels.accessOrder, id: \.self) { key in
                Button {
                    filter.access = key
                } label: {
                    if filter.access == key {
                        Label(CatalogLabels.access(key), systemImage: "checkmark")
                    } else {
                        Text(CatalogLabels.access(key))
                    }
                }
            }
        } label: {
            filterChip(title: filter.access.map { CatalogLabels.access($0) } ?? "门槛",
                       active: filter.access != nil,
                       symbol: "lock.open")
        }
    }

    private var favoritesChip: some View {
        Button {
            favoritesOnly.toggle()
        } label: {
            filterChip(title: favoritesOnly ? "只看收藏" : "收藏",
                       active: favoritesOnly,
                       symbol: favoritesOnly ? "star.fill" : "star")
        }
        .buttonStyle(.plain)
    }

    private var providerMenu: some View {
        Menu {
            Button {
                filter.provider = nil
            } label: {
                if filter.provider == nil {
                    Label("全部平台", systemImage: "checkmark")
                } else {
                    Text("全部平台")
                }
            }
            Divider()
            ForEach(directory.doc.providers) { provider in
                Button {
                    filter.provider = provider.slug
                } label: {
                    if filter.provider == provider.slug {
                        Label(provider.nameZh, systemImage: "checkmark")
                    } else {
                        Text(provider.nameZh)
                    }
                }
            }
        } label: {
            filterChip(title: filter.provider.flatMap { directory.provider(slug: $0)?.nameZh } ?? "平台",
                       active: filter.provider != nil,
                       symbol: "server.rack")
        }
    }

    private func filterChip(title: String, active: Bool, symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .bold))
        }
        .foregroundColor(active ? Ink.cinnabar : Ink.inkSoft)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Capsule().fill(active ? Ink.cinnabar.opacity(0.13) : Ink.surface.opacity(0.9)))
        .overlay(Capsule().stroke(active ? Ink.cinnabar.opacity(0.35) : Ink.hairline, lineWidth: 1))
    }

    private var resultRow: some View {
        HStack(spacing: 6) {
            Text("\(matchCount) 个入口")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Ink.inkFaint)
            if filter.isActive || favoritesOnly {
                Text("· 已筛选（\(sections.count) 个平台）")
                    .font(.system(size: 12))
                    .foregroundColor(Ink.inkFaint)
            }
            if favoritesOnly && favorites.ids.isEmpty {
                Text("· 还没有收藏")
                    .font(.system(size: 12))
                    .foregroundColor(Ink.cinnabar)
            }
            Spacer()
        }
        .padding(.top, 2)
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { toast = nil }
        }
    }

    private func providerSection(_ section: ModelSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(section.provider.nameZh)
                    .font(Ink.serif(17, .semibold))
                    .foregroundColor(Ink.ink)
                Text("\(section.models.count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Ink.inkFaint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Ink.ink.opacity(0.06)))
                Spacer(minLength: 4)
                if section.provider.isCustom {
                    InkTag(text: "自定义", tint: Ink.cinnabar)
                } else if section.provider.isExtended {
                    InkTag(text: "扩充", tint: Ink.indigo)
                }
                if section.provider.isWebOnly {
                    InkTag(text: "仅网页", tint: Ink.inkFaint)
                } else if section.provider.needsKey {
                    InkTag(text: "需 Key", tint: Ink.gold)
                } else {
                    InkTag(text: "免密钥", tint: Ink.moss)
                }
            }
            VStack(spacing: 8) {
                ForEach(section.models) { model in
                    ZStack(alignment: .topTrailing) {
                        NavigationLink {
                            ModelDetailView(model: model)
                        } label: {
                            ModelRow(model: model)
                        }
                        .buttonStyle(.plain)

                        Button {
                            favorites.toggle(model.id)
                            showToast(favorites.contains(model.id) ? "已收藏「\(model.name)」" : "已取消收藏")
                        } label: {
                            Image(systemName: favorites.contains(model.id) ? "star.fill" : "star")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(favorites.contains(model.id) ? Ink.gold : Ink.inkFaint.opacity(0.55))
                                .padding(11)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(favorites.contains(model.id) ? "取消收藏" : "收藏")
                    }
                }
            }
        }
    }
}

struct ModelRow: View {
    let model: FreeModel

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(model.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Ink.ink)
                        .lineLimit(1)
                    if model.isDegraded {
                        InkTag(text: "受限", tint: Ink.gold)
                    }
                    if model.isCustom {
                        InkTag(text: "自定义", tint: Ink.cinnabar)
                    }
                    Spacer(minLength: 22)
                }
                Text(model.descZh)
                    .font(.system(size: 12))
                    .foregroundColor(Ink.inkSoft)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                WrapStack(spacing: 5, lineSpacing: 5) {
                    ForEach(Array(model.types.prefix(3)), id: \.self) { type in
                        InkTag(text: CatalogLabels.type(type), tint: Ink.indigo)
                    }
                    ForEach(Array(model.accessLabelList.prefix(2)), id: \.self) { label in
                        InkTag(text: label, tint: Ink.moss)
                    }
                    if model.mayTrain {
                        InkTag(text: "可能训练", tint: Ink.cinnabar)
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Ink.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Ink.hairline, lineWidth: 1)
        )
    }
}
