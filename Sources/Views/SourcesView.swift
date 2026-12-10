import SwiftUI

struct SourcesView: View {
    @EnvironmentObject private var app: AppModel
    @State private var input = ""
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                VStack(alignment: .leading, spacing: 10) {
                    Text("导入音源脚本")
                        .font(.headline)
                    Text("支持在线链接（http/https）或直接粘贴脚本源码。脚本是洛雪音源那套 v2 协议，导入后自动启用。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    TextEditor(text: $input)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(height: 120)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                        )

                    HStack {
                        Button {
                            Task {
                                importing = true
                                await app.importSource(from: input)
                                importing = false
                                if app.errorText == nil { input = "" }
                            }
                        } label: {
                            Label(importing ? "导入中…" : "导入并启用", systemImage: "square.and.arrow.down")
                        }
                        .disabled(importing || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Spacer()

                        Text(app.statusText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if let error = app.errorText {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))

                VStack(alignment: .leading, spacing: 10) {
                    Text("已导入的音源")
                        .font(.headline)

                    if app.sources.isEmpty {
                        Text("还没有音源。没有音源时搜索和播放都不可用。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(app.sources) { profile in
                            HStack(spacing: 12) {
                                Image(systemName: app.activeSourceID == profile.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(app.activeSourceID == profile.id ? Color.accentColor : Color.secondary)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                    Text(profile.addedAt.formatted(date: .numeric, time: .shortened))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Button("启用") { app.activate(profile) }
                                    .buttonStyle(.bordered)
                                    .disabled(app.activeSourceID == profile.id)

                                Button(role: .destructive) {
                                    app.removeSource(profile)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.bordered)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.06)))
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("当前脚本支持的平台")
                        .font(.headline)
                    if app.platforms.isEmpty {
                        Text("—（脚本加载后才会出现）")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 8) {
                            ForEach(app.platforms) { platform in
                                Text(platform.name)
                                    .font(.caption)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .frame(maxWidth: 900, alignment: .leading)
    }
}