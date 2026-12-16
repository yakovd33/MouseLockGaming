import SwiftUI

struct HomeView: View {
    @ObservedObject var bookmarkStore: BookmarkStore
    @ObservedObject var settings: AppSettings

    let onSelectGame: (GameItem) -> Void
    let onOpenSettings: () -> Void
    let onSubmitSearch: (String) -> Void

    @State private var isShowingAddBookmark = false
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool
    @ObservedObject private var playStatsStore = PlayStatsStore.shared
    private let gridColumns: [GridItem] = [
        GridItem(.adaptive(minimum: 220, maximum: 340), spacing: 16, alignment: .top)
    ]

    var body: some View {
        ZStack {
            backgroundGradient

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(spacing: 12) {
                        headerBanner
                        controlsTipStrip
                    }

                    searchField

                    if isSearching {
                        searchResultsSection
                    } else {
                        if !playStatsStore.stats.isEmpty {
                            statsStrip
                            recentlyPlayedSection
                        }
                    }

                    customURLsTopSliderSection

                    sectionBlock(
                        title: "Featured Browser Games",
                        subtitle: "Mouse & Keyboard Ready",
                        icon: "gamecontroller.fill",
                        iconColor: Color(hex: "6385F7")
                    ) {
                        LazyVGrid(columns: gridColumns, spacing: 16) {
                            ForEach(GameItem.featuredGames) { item in
                                GameCardView(item: item) {
                                    onSelectGame(item)
                                }
                            }
                        }
                    }

                    ForEach(GameItem.genreCategories) { category in
                        sectionBlock(
                            title: category.title,
                            subtitle: category.subtitle,
                            icon: category.symbolName,
                            iconColor: Color(hex: category.accentHex)
                        ) {
                            LazyVGrid(columns: gridColumns, spacing: 16) {
                                ForEach(category.games) { item in
                                    GameCardView(item: item) {
                                        onSelectGame(item)
                                    }
                                }
                            }
                        }
                    }

                    sectionBlock(
                        title: "Classic Browser Ports",
                        subtitle: "Ported2Browser & WebAssembly PC Classics",
                        icon: "cpu.fill",
                        iconColor: Color(hex: "EC4899")
                    ) {
                        LazyVGrid(columns: gridColumns, spacing: 16) {
                            ForEach(GameItem.classicBrowserPorts) { item in
                                GameCardView(item: item) {
                                    onSelectGame(item)
                                }
                            }
                        }
                    }

                    sectionBlock(
                        title: "Browser Port Directories & Retro Hubs",
                        subtitle: "Ported2Browser & Similar Web Port Libraries",
                        icon: "square.stack.3d.up.fill",
                        iconColor: Color(hex: "10B981")
                    ) {
                        LazyVGrid(columns: gridColumns, spacing: 16) {
                            ForEach(GameItem.browserPortDirectories) { item in
                                GameCardView(item: item) {
                                    onSelectGame(item)
                                }
                            }
                        }
                    }

                    sectionBlock(
                        title: "Gaming Websites & Portals",
                        subtitle: "Discover & Stream WebGL Titles",
                        icon: "globe",
                        iconColor: Color(hex: "38BDF8")
                    ) {
                        LazyVGrid(columns: gridColumns, spacing: 16) {
                            ForEach(GameItem.gamingPortals) { item in
                                GameCardView(item: item) {
                                    onSelectGame(item)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $isShowingAddBookmark) {
            AddBookmarkSheet { title, rawURL, subtitle in
                bookmarkStore.addBookmark(title: title, rawURL: rawURL, subtitle: subtitle)
            }
            .presentationDetents([.medium])
        }
    }

    // MARK: - Background & Header

    private var backgroundGradient: some View {
        ZStack {
            Color(hex: "0E1116").ignoresSafeArea()
            RadialGradient(
                colors: [Color(hex: "1E294B").opacity(0.45), Color.clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()
        }
    }

    private var headerBanner: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "4F46E5"), Color(hex: "0EA5E9")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 48, height: 48)
                Image(systemName: "cursorarrow.motionlines")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("MouseLock Gaming")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("Native Pointer Lock & Hardware Keyboard Browser")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.60))
            }

            Spacer(minLength: 8)

            mouseStatusBadge
        }
        .padding(16)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var mouseStatusBadge: some View {
        Button(action: onOpenSettings) {
            HStack(spacing: 7) {
                Circle()
                    .fill(settings.isMouseConnected ? Color(hex: "22C55E") : Color(hex: "F59E0B"))
                    .frame(width: 8, height: 8)

                Text(settings.isMouseConnected ? (settings.connectedMouseName ?? "Mouse Ready") : "No Mouse")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var controlsTipStrip: some View {
        Button(action: onOpenSettings) {
            HStack(spacing: 12) {
                Image(systemName: "cursorarrow.slash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(hex: "38BDF8"))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Cursor hides automatically during Mouse Lock")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Hold Shift + Ctrl anytime to temporarily show cursor • Esc to unlock • Sensitivity \(String(format: "%.2fx", settings.mouseSensitivity))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(hex: "818CF8"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color(hex: "4F46E5").opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(hex: "6385F7").opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Search

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Every game the home screen knows about, including custom bookmarks.
    private var catalog: [GameItem] {
        bookmarkStore.bookmarks
            + GameItem.featuredGames
            + GameItem.genreCategories.flatMap(\.games)
            + GameItem.classicBrowserPorts
            + GameItem.browserPortDirectories
            + GameItem.gamingPortals
    }

    /// Matches title, tag/genre (subtitle) and host, case-insensitively.
    private var searchMatches: [GameItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return [] }
        return catalog.filter { item in
            [item.title, item.subtitle, item.hostDisplay].contains { $0.lowercased().contains(query) }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Menu {
                SearchEnginePicker(settings: settings)
                    .pickerStyle(.inline)
            } label: {
                HStack(spacing: 5) {
                    Text(settings.searchEngine.displayName)
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(hex: "9BBCFF"))
                .lineLimit(1)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Search engine")
            .accessibilityValue(settings.searchEngine.displayName)

            Divider().frame(height: 20)

            TextField("Search games or URLs", text: $searchText)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(.white)
                .submitLabel(.search)
                .onSubmit(submitSearch)

            if isSearching {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")

                Button(action: submitSearch) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color(hex: "9BBCFF"))
                }
                .accessibilityLabel("Search with \(settings.searchEngine.displayName)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 3)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func submitSearch() {
        guard isSearching else { return }
        searchFocused = false
        onSubmitSearch(searchText)
    }

    private var searchResultsSection: some View {
        sectionBlock(
            title: "Search Results",
            subtitle: "\(searchMatches.count) match\(searchMatches.count == 1 ? "" : "es")",
            icon: "magnifyingglass",
            iconColor: Color(hex: "818CF8")
        ) {
            if searchMatches.isEmpty {
                Text("No games match \"\(searchText)\".")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.6))
            } else {
                LazyVGrid(columns: gridColumns, spacing: 16) {
                    ForEach(searchMatches) { item in
                        GameCardView(item: item) {
                            onSelectGame(item)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Stats & Recently Played

    private var statsStrip: some View {
        HStack(spacing: 12) {
            statTile(value: "\(playStatsStore.stats.count)", label: "Games played", icon: "gamecontroller.fill")
            statTile(value: "\(playStatsStore.totalLaunches)", label: "Sessions", icon: "play.fill")
            statTile(
                value: PlayStatsStore.formatDuration(playStatsStore.totalPlaySeconds),
                label: "Total playtime",
                icon: "clock.fill"
            )
        }
    }

    private func statTile(value: String, label: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color(hex: "38BDF8"))
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    /// Most recently opened games, resolved to catalog entries where possible.
    private var recentlyPlayedItems: [GameItem] {
        var catalogByKey: [String: GameItem] = [:]
        for item in catalog {
            let key = BookmarkStore.canonicalKey(for: item.urlString)
            if catalogByKey[key] == nil {
                catalogByKey[key] = item
            }
        }
        return playStatsStore.recentlyPlayedKeys.prefix(8).map { key in
            catalogByKey[key] ?? GameItem(
                title: URL(string: key)?.host?.replacingOccurrences(of: "www.", with: "") ?? key,
                urlString: key,
                subtitle: "Recently played"
            )
        }
    }

    private var recentlyPlayedSection: some View {
        sectionBlock(
            title: "Recently Played",
            subtitle: "Jump back in where you left off",
            icon: "clock.arrow.circlepath",
            iconColor: Color(hex: "F472B6")
        ) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(recentlyPlayedItems) { item in
                        GameCardView(item: item) {
                            onSelectGame(item)
                        }
                        .frame(width: 256)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Sections

    private func sectionBlock<Content: View>(
        title: String,
        subtitle: String,
        icon: String,
        iconColor: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(iconColor)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.50))
                }

                Spacer()
            }

            content()
        }
    }

    private var customURLsTopSliderSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "star.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: "FBBF24"))

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 7) {
                        Text("My Custom URLs")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)

                        if !bookmarkStore.bookmarks.isEmpty {
                            Text("\(bookmarkStore.bookmarks.count)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: "FBBF24"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color(hex: "FBBF24").opacity(0.16), in: Capsule())
                        }
                    }
                    Text("Swipe your bookmarks • Tap ★ inside any page to save")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.50))
                }

                Spacer()

                Button {
                    isShowingAddBookmark = true
                } label: {
                    Label("Add URL", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color(hex: "4F46E5"), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if bookmarkStore.bookmarks.isEmpty {
                Button {
                    isShowingAddBookmark = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(Color(hex: "FBBF24"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("No custom URLs yet")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("Tap here to add a game URL, or tap ★ in the address bar while playing any game.")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.white.opacity(0.58))
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                Color.white.opacity(0.12),
                                style: StrokeStyle(lineWidth: 1, dash: [6, 5])
                            )
                    )
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 14) {
                        ForEach(bookmarkStore.bookmarks) { item in
                            GameCardView(
                                item: item,
                                onTap: { onSelectGame(item) },
                                onDelete: { bookmarkStore.deleteBookmark(id: item.id) }
                            )
                            .frame(width: 256)
                        }

                        addMoreSliderCard
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var addMoreSliderCard: some View {
        Button {
            isShowingAddBookmark = true
        } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color(hex: "818CF8"))
                Text("Add URL")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .frame(width: 136, height: 196)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(0.14),
                        style: StrokeStyle(lineWidth: 1, dash: [6, 5])
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
