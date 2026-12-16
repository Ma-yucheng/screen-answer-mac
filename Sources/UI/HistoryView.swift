import SwiftUI
import AppKit

final class HistoryUIState: ObservableObject {
    @Published var query: String = ""
    @Published var confirmClear: Bool = false
}

func formatHistoryDate(_ date: Date) -> String {
    let calendar = Calendar.current
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    if calendar.isDateInToday(date) {
        formatter.dateFormat = "今天 HH:mm"
    } else if calendar.isDateInYesterday(date) {
        formatter.dateFormat = "昨天 HH:mm"
    } else {
        formatter.dateFormat = "M月d日 HH:mm"
    }
    return formatter.string(from: date)
}

struct HistoryView: View {
    @ObservedObject var model: AppModel
    @StateObject private var ui = HistoryUIState()

    private var accent: Color { model.accentTheme.color }

    private var filtered: [HistoryEntry] {
        let query = ui.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return model.history }
        return model.history.filter { entry in
            if entry.ocrText.lowercased().contains(query) { return true }
            if entry.mode.title.lowercased().contains(query) { return true }
            if entry.model.lowercased().contains(query) { return true }
            for turn in entry.turns {
                if turn.answer.lowercased().contains(query) { return true }
                if let q = turn.userText?.lowercased(), q.contains(query) { return true }
            }
            return false
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            searchBar
            if model.history.isEmpty {
                emptyState
            } else if filtered.isEmpty {
                noResultsState
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered) { entry in
                            HistoryRowView(
                                entry: entry,
                                accent: accent,
                                imageURL: entry.imageFile.map { model.historyImageURL(named: $0) },
                                onOpen: {
                                    model.loadHistoryEntry(entry)
                                    NotificationCenter.default.post(name: .saHideHistory, object: nil)
                                },
                                onDelete: { model.deleteHistoryEntry(entry) }
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 18)
                }
            }
        }
        .frame(width: 470, height: 620)
        .background(AppBackground())
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .alert("清空全部历史记录？", isPresented: $ui.confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { model.clearHistory() }
        } message: {
            Text("这会删除所有已保存的截图与回答，且无法恢复。")
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accent.opacity(0.14))
                    .frame(width: 30, height: 30)
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
            }
            Text("历史记录")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(SATheme.text)
            Text("\(model.history.count) 条")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(SATheme.textTertiary)
            Spacer(minLength: 8)
            if !model.history.isEmpty {
                Button("清空全部") { ui.confirmClear = true }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(SATheme.textTertiary)
                    .help("删除所有历史记录与截图")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(SATheme.textTertiary)
            TextField("搜索题目、回答或模式", text: $ui.query)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(SATheme.text)
            if !ui.query.isEmpty {
                Button {
                    ui.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(SATheme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.26))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 20)
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.045))
                    .frame(width: 72, height: 72)
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(SATheme.textTertiary)
            }
            Text("还没有历史记录")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(SATheme.text)
            Text("每完成一次解答，都会连同识别框截图一起保存在这里，方便回看和继续追问。")
                .font(.system(size: 12))
                .foregroundStyle(SATheme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 290)
            Button {
                NotificationCenter.default.post(name: .saHideHistory, object: nil)
                model.captureAndAnswer()
            } label: {
                Label("识别框选内容并解答", systemImage: "sparkles")
            }
            .buttonStyle(PrimaryButtonStyle(color: accent, horizontal: 16, vertical: 8, fontSize: 12.5))
            .padding(.top, 4)
            Spacer(minLength: 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 20)
    }

    private var noResultsState: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 30)
            Image(systemName: "magnifyingglass")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(SATheme.textTertiary)
            Text("没有找到匹配的记录")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(SATheme.textSecondary)
            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct HistoryRowView: View {
    let entry: HistoryEntry
    let accent: Color
    let imageURL: URL?
    let onOpen: () -> Void
    let onDelete: () -> Void

    @StateObject private var hover = HoverState()

    private var thumbnail: NSImage? {
        guard let imageURL else { return nil }
        return ThumbnailCache.shared.image(at: imageURL, maxPixelSize: 320)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Button(action: onOpen) {
                HStack(alignment: .top, spacing: 11) {
                    thumbnailView
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: entry.mode.icon)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(accent)
                            Text(entry.mode.title)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(accent)
                            Text("·")
                                .font(.system(size: 10))
                                .foregroundStyle(SATheme.textTertiary)
                            Text(formatHistoryDate(entry.updatedAt))
                                .font(.system(size: 10.5))
                                .foregroundStyle(SATheme.textTertiary)
                            Spacer(minLength: 0)
                        }
                        Text(entry.previewText)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(SATheme.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(entry.plainAnswerPreview.isEmpty ? "（没有回答）" : entry.plainAnswerPreview)
                            .font(.system(size: 11.5))
                            .foregroundStyle(SATheme.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .lineSpacing(1.5)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(hover.isHovering ? SATheme.danger.opacity(0.9) : SATheme.textTertiary.opacity(0.65))
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(hover.isHovering ? Color.white.opacity(0.06) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .help("删除这条历史记录")
            .padding(.top, 1)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(hover.isHovering ? 0.065 : 0.032))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(hover.isHovering ? 0.12 : 0.06), lineWidth: 1)
        )
        .onHover { hover.isHovering = $0 }
    }

    private var thumbnailView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#16233B"), Color(hex: "#0B1322")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "viewfinder")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(accent.opacity(0.55))
            }
        }
        .frame(width: 86, height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
        )
    }
}
