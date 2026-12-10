import Foundation
import Combine

@MainActor
final class AppModel: ObservableObject {
    @Published var sources: [SourceProfile] = []
    @Published var activeSourceID: UUID?
    @Published var platformKey: String = ""
    @Published var statusText: String = "未导入音源"
    @Published var results: [Song] = []
    @Published var searching: Bool = false
    @Published var errorText: String?

    let engine = LxScriptEngine()
    let player = PlayerEngine()
    let library = LibraryStore()

    private var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var sourcesURL: URL { documents.appendingPathComponent("sources.json") }

    init() {
        loadSources()
        if let id = activeSourceID, let profile = sources.first(where: { $0.id == id }) {
            activate(profile)
        }
    }

    var platforms: [PlatformOption] { engine.supportedSources }

    var currentPlatformName: String {
        platforms.first(where: { $0.key == platformKey })?.name ?? "—"
    }

    // MARK: - 音源管理

    private func loadSources() {
        if let data = try? Data(contentsOf: sourcesURL),
           let list = try? JSONDecoder().decode([SourceProfile].self, from: data) {
            sources = list
        }
        if let raw = UserDefaults.standard.string(forKey: "activeSource"), let uuid = UUID(uuidString: raw) {
            activeSourceID = uuid
        }
    }

    private func saveSources() {
        guard let data = try? JSONEncoder().encode(sources) else { return }
        try? data.write(to: sourcesURL, options: .atomic)
        if let id = activeSourceID {
            UserDefaults.standard.set(id.uuidString, forKey: "activeSource")
        }
    }

    func importSource(from input: String) async {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        statusText = "正在下载音源…"
        errorText = nil
        do {
            var script = trimmed
            if trimmed.hasPrefix("http") {
                guard let url = URL(string: trimmed) else { throw LxError.message("链接不合法") }
                let (data, _) = try await URLSession.shared.data(from: url)
                guard let text = String(data: data, encoding: .utf8) else {
                    throw LxError.message("音源内容不是 UTF-8 文本（可能是压缩包或二进制）")
                }
                script = text
            }
            guard script.contains("lx.on") || script.contains("EVENT_NAMES") else {
                throw LxError.message("这段内容不像洛雪音源脚本，缺 lx.on / EVENT_NAMES")
            }
            let profile = SourceProfile(id: UUID(), name: "音源 " + String(sources.count + 1), script: script, addedAt: Date())
            sources.append(profile)
            saveSources()
            activate(profile)
        } catch {
            statusText = "导入失败"
            errorText = error.localizedDescription
        }
    }

    func activate(_ profile: SourceProfile) {
        errorText = nil
        do {
            try engine.load(script: profile.script, name: profile.name)
            activeSourceID = profile.id
            UserDefaults.standard.set(profile.id.uuidString, forKey: "activeSource")
            if let first = engine.supportedSources.first {
                platformKey = first.key
                statusText = "已就绪：" + profile.name
            } else if engine.isReady {
                statusText = "脚本已加载，但没声明支持的平台"
            } else {
                statusText = "脚本加载了，没收到 inited 事件（可能不兼容 v2 协议）"
            }
        } catch {
            statusText = "加载失败"
            errorText = error.localizedDescription
        }
    }

    func removeSource(_ profile: SourceProfile) {
        sources.removeAll { $0.id == profile.id }
        if activeSourceID == profile.id {
            activeSourceID = nil
            engine.reset()
            statusText = "未导入音源"
            platformKey = ""
            results = []
        }
        saveSources()
    }

    // MARK: - 搜索与播放

    func search(_ keyword: String) async {
        let word = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return }
        let platform = platforms.first(where: { $0.key == platformKey }) ?? platforms.first
        guard let platform = platform else {
            errorText = "还没有可用音源，先去「音源」页导入"
            return
        }
        searching = true
        errorText = nil
        defer { searching = false }
        do {
            let info: [String: Any] = ["keyword": word, "page": 1, "limit": 40]
            let result = try await engine.call(action: "search", source: platform.key, info: info)

            var list: [[String: Any]] = []
            if let dict = result as? [String: Any] {
                list = (dict["list"] as? [[String: Any]]) ?? (dict["data"] as? [[String: Any]]) ?? []
            } else if let array = result as? [[String: Any]] {
                list = array
            }
            results = list.compactMap { Song.from(json: $0, fallbackSource: platform.key) }
            if results.isEmpty {
                errorText = "音源返回了空列表，换个关键词或换音源试试"
            }
        } catch {
            errorText = error.localizedDescription
        }
    }

    func play(_ song: Song) async {
        errorText = nil
        do {
            let info: [String: Any] = ["type": "128k", "musicInfo": song.jsonObject]
            let result = try await engine.call(action: "musicUrl", source: song.source, info: info)
            guard let urlString = result as? String, let url = URL(string: urlString) else {
                errorText = "音源没给出可用的播放地址"
                return
            }
            player.play(song, url: url)
            await loadLyric(for: song)
        } catch {
            errorText = error.localizedDescription
        }
    }

    func loadLyric(for song: Song) async {
        do {
            let info: [String: Any] = ["musicInfo": song.jsonObject]
            let result = try await engine.call(action: "lyric", source: song.source, info: info)
            if let dict = result as? [String: Any],
               let raw = dict["lyric"] as? String {
                player.lyrics = LrcParser.parse(raw)
            }
        } catch {
            player.lyrics = []
        }
    }
}