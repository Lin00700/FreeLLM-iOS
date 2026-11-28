import SwiftUI

struct ChannelPickerView: View {
    let sections: [ChannelSection]
    var onSelect: (ChatChannel) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [ChannelSection] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return sections }
        return sections.compactMap { section in
            let hits = section.channels.filter {
                ($0.provider.nameZh + " " + $0.provider.name + " " + $0.title + " " + $0.apiModel)
                    .lowercased()
                    .contains(text)
            }
            return hits.isEmpty ? nil : ChannelSection(title: section.title, note: section.note, channels: hits)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 13))
                                .foregroundColor(Ink.inkFaint)
                            TextField("搜索平台或模型", text: $query)
                                .font(.system(size: 14))
                                .textInputAutocapitalization(.never)
                                .disableAutocorrection(true)
                        }
                        .inkField()

                        ForEach(filtered) { section in
                            VStack(alignment: .leading, spacing: 8) {
                                InkSectionLabel(text: section.title)
                                Text(section.note)
                                    .font(.system(size: 11))
                                    .foregroundColor(Ink.inkFaint)
                                VStack(spacing: 6) {
                                    ForEach(section.channels) { channel in
                                        Button {
                                            onSelect(channel)
                                        } label: {
                                            HStack(spacing: 10) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(channel.title)
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundColor(Ink.ink)
                                                    Text(channel.subtitle)
                                                        .font(.system(size: 10.5))
                                                        .foregroundColor(Ink.inkFaint)
                                                        .lineLimit(1)
                                                }
                                                Spacer(minLength: 4)
                                                if channel.needsKey {
                                                    Image(systemName: "key.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundColor(Ink.gold)
                                                }
                                                Image(systemName: "chevron.right")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundColor(Ink.inkFaint.opacity(0.6))
                                            }
                                            .padding(12)
                                            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Ink.surface))
                                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Ink.hairline, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        if sections.count <= 1 {
                            VStack(alignment: .leading, spacing: 6) {
                                InkSectionLabel(text: "想要更多通道？")
                                Text("到「密钥」页保存 OpenRouter、Groq、Cerebras、Google AI Studio、智谱、B.AI 等平台的 API Key，这里会多出各自的免费模型。")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(Ink.inkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Ink.surface.opacity(0.7)))
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
            }
            .navigationTitle("选择通道")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Ink.inkSoft)
                }
            }
        }
    }
}
