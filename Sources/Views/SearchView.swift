import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var app: AppModel
    @State private var keyword = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                TextField("搜索歌曲 / 歌手", text: $keyword)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await app.search(keyword) } }

                Button {
                    Task { await app.search(keyword) }
                } label: {
                    Label("搜索", systemImage: "magnifyingglass")
                }
                .keyboardShortcut(.defaultAction)
                .disabled(app.searching)

                if !app.platforms.isEmpty {
                    Picker("", selection: Binding(
                        get: { app.platformKey },
                        set: { app.platformKey = $0 }
                    )) {
                        ForEach(app.platforms) { platform in
                            Text(platform.name).tag(platform.key)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 150)
                }
            }
            .padding()

            if let error = app.errorText {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }

            if app.searching {
                ProgressView("搜索中…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if app.results.isEmpty {
                EmptyHint(
                    icon: "music.note.list",
                    title: "还没有结果",
                    message: app.platforms.isEmpty ? "先到「音源」页导入一个洛雪音源脚本" : "输入关键词后回车搜索"
                )
            } else {
                List(app.results) { song in
                    SongRow(song: song)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task { await app.play(song) }
                        }
                }
                .listStyle(.plain)
            }
        }
    }
}

struct SongRow: View {
    @EnvironmentObject private var app: AppModel
    let song: Song

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: app.player.current?.id == song.id ? "waveform" : "music.note")
                .foregroundStyle(app.player.current?.id == song.id ? Color.accentColor : Color.secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(song.name)
                    .font(.body)
                    .lineLimit(1)
                Text(song.singer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if !song.albumName.isEmpty {
                Text(song.albumName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: 220, alignment: .trailing)
            }

            if !song.interval.isEmpty {
                Text(song.interval)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }

            Button {
                app.library.toggle(song)
            } label: {
                Image(systemName: app.library.isFavorite(song) ? "heart.fill" : "heart")
                    .foregroundStyle(app.library.isFavorite(song) ? Color.pink : Color.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}

struct LibraryView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        if app.library.favorites.isEmpty {
            EmptyHint(
                icon: "heart",
                title: "收藏夹是空的",
                message: "搜索结果右侧点心形就能收藏"
            )
        } else {
            List {
                ForEach(app.library.favorites) { song in
                    SongRow(song: song)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task { await app.play(song) }
                        }
                }
            }
            .listStyle(.plain)
        }
    }
}

struct EmptyHint: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
