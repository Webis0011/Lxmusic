import SwiftUI

@main
struct LxMusicPadApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.dark)
        }
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case search = "搜索"
    case library = "我的收藏"
    case sources = "音源"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .search: return "magnifyingglass"
        case .library: return "heart"
        case .sources: return "antenna.radiowaves.left.and.right"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @State private var section: AppSection = .search
    @State private var showNowPlaying = false

    var body: some View {
        NavigationSplitView {
            List {
                Section("洛雪 Pad") {
                    ForEach(AppSection.allCases) { item in
                        Button {
                            section = item
                        } label: {
                            HStack {
                                Label(item.rawValue, systemImage: item.icon)
                                Spacer()
                                if section == item {
                                    Image(systemName: "chevron.right")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(section == item ? Color.accentColor : Color.primary)
                    }
                }
                Section("状态") {
                    Text(app.statusText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        } detail: {
            VStack(spacing: 0) {
                Group {
                    switch section {
                    case .search: SearchView()
                    case .library: LibraryView()
                    case .sources: SourcesView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                PlayerBar(showNowPlaying: $showNowPlaying)
            }
            .sheet(isPresented: $showNowPlaying) {
                NowPlayingView()
                    .environmentObject(app)
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
}