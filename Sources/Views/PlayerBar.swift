import SwiftUI

struct PlayerBar: View {
    @EnvironmentObject private var app: AppModel
    @Binding var showNowPlaying: Bool

    var body: some View {
        HStack(spacing: 16) {
            Button {
                app.player.toggle()
            } label: {
                Image(systemName: app.player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 32))
            }
            .buttonStyle(.plain)
            .disabled(app.player.current == nil)

            VStack(alignment: .leading, spacing: 2) {
                Text(app.player.current?.name ?? "未在播放")
                    .lineLimit(1)
                Text(app.player.current?.singer ?? "选中一首歌开始播放")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 220, alignment: .leading)

            Text(timeText(app.player.time))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            Slider(
                value: Binding(
                    get: { min(app.player.time, max(app.player.duration, 0.1)) },
                    set: { app.player.seek(to: $0) }
                ),
                in: 0...max(app.player.duration, 0.1)
            )
            .disabled(app.player.duration <= 0)

            Text(timeText(app.player.duration))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            Button {
                showNowPlaying = true
            } label: {
                Label("歌词", systemImage: "text.alignleft")
            }
            .disabled(app.player.current == nil)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

struct NowPlayingView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.player.current?.name ?? "未在播放")
                        .font(.title2.bold())
                    Text(app.player.current?.singer ?? "")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("关闭") { dismiss() }
            }
            .padding(24)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if app.player.lyrics.isEmpty {
                            Text("暂无歌词（音源可能没返回，或这首歌没有 LRC）")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.top, 40)
                        } else {
                            ForEach(Array(app.player.lyrics.enumerated()), id: \.element.id) { index, line in
                                Text(line.text)
                                    .font(.title3)
                                    .foregroundStyle(index == currentIndex ? Color.accentColor : Color.secondary)
                                    .id(line.id)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
                }
                .onChange(of: currentIndex) { newValue in
                    guard let line = app.player.lyrics[safe: newValue] else { return }
                    withAnimation {
                        proxy.scrollTo(line.id, anchor: .center)
                    }
                }
            }
        }
        .frame(minWidth: 560, minHeight: 420)
    }

    private var currentIndex: Int {
        var index = 0
        for (offset, line) in app.player.lyrics.enumerated() where line.time <= app.player.time + 0.2 {
            index = offset
        }
        return index
    }
}