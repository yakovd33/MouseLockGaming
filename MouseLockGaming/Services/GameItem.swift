import SwiftUI

struct GameItem: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var title: String
    var urlString: String
    var subtitle: String
    var symbolName: String
    var accentHexStart: String
    var accentHexEnd: String
    var isCustom: Bool

    init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        subtitle: String,
        symbolName: String = "gamecontroller.fill",
        accentHexStart: String = "4F46E5",
        accentHexEnd: String = "0EA5E9",
        isCustom: Bool = false
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.accentHexStart = accentHexStart
        self.accentHexEnd = accentHexEnd
        self.isCustom = isCustom
    }

    var url: URL? {
        URL(string: urlString)
    }

    var hostDisplay: String {
        url?.host?.replacingOccurrences(of: "www.", with: "") ?? urlString
    }

    var gradientColors: [Color] {
        [Color(hex: accentHexStart), Color(hex: accentHexEnd)]
    }
}

struct GameCategory: Identifiable {
    let title: String
    let subtitle: String
    let symbolName: String
    let accentHex: String
    let games: [GameItem]

    var id: String { title }
}

extension GameItem {
    static let genreCategories: [GameCategory] = [
        GameCategory(
            title: "Shooters & Battle Royale",
            subtitle: "Arena matches and last-player-standing games",
            symbolName: "scope",
            accentHex: "F97316",
            games: [
                GameItem(id: UUID(uuidString: "E5000001-0000-4000-8000-000000000001")!,
                         title: "ev.io", urlString: "https://ev.io/",
                         subtitle: "Shooter • Arena", symbolName: "scope",
                         accentHexStart: "7C3AED", accentHexEnd: "1E3A8A"),
                GameItem(id: UUID(uuidString: "E5000001-0000-4000-8000-000000000002")!,
                         title: "Venge.io", urlString: "https://venge.io/",
                         subtitle: "Shooter • Multiplayer", symbolName: "target",
                         accentHexStart: "DC2626", accentHexEnd: "7C2D12"),
                GameItem(id: UUID(uuidString: "E5000001-0000-4000-8000-000000000003")!,
                         title: "Suroi", urlString: "https://suroi.io/",
                         subtitle: "Battle Royale • Multiplayer", symbolName: "bolt.shield.fill",
                         accentHexStart: "059669", accentHexEnd: "14532D"),
                GameItem(id: UUID(uuidString: "E5000001-0000-4000-8000-000000000004")!,
                         title: "Zombs Royale", urlString: "https://zombsroyale.io/",
                         subtitle: "Battle Royale • Multiplayer", symbolName: "shield.fill",
                         accentHexStart: "CA8A04", accentHexEnd: "92400E"),
                GameItem(id: UUID(uuidString: "E5000001-0000-4000-8000-000000000005")!,
                         title: "diep.io", urlString: "https://diep.io/",
                         subtitle: "Shooter • Tanks", symbolName: "circle.hexagongrid.fill",
                         accentHexStart: "2563EB", accentHexEnd: "312E81")
            ]
        ),
        GameCategory(
            title: "Racing & Driving",
            subtitle: "Racing tracks and kart battles",
            symbolName: "car.fill",
            accentHex: "38BDF8",
            games: [
                GameItem(id: UUID(uuidString: "E5000002-0000-4000-8000-000000000001")!,
                         title: "Smash Karts", urlString: "https://smashkarts.io/",
                         subtitle: "Racing • Kart Battle", symbolName: "car.fill",
                         accentHexStart: "EA580C", accentHexEnd: "BE123C"),
                GameItem(id: UUID(uuidString: "E5000002-0000-4000-8000-000000000002")!,
                         title: "PolyTrack", urlString: "https://polytrack.io/",
                         subtitle: "Racing • Time Trial", symbolName: "flag.checkered",
                         accentHexStart: "0891B2", accentHexEnd: "1D4ED8")
            ]
        ),
        GameCategory(
            title: "Sandbox & Survival",
            subtitle: "Build, explore and experiment",
            symbolName: "cube.fill",
            accentHex: "22C55E",
            games: [
                GameItem(id: UUID(uuidString: "E5000003-0000-4000-8000-000000000001")!,
                         title: "Bloxd.io", urlString: "https://bloxd.io/",
                         subtitle: "Sandbox • Multiplayer", symbolName: "cube.fill",
                         accentHexStart: "16A34A", accentHexEnd: "166534"),
                GameItem(id: UUID(uuidString: "E5000003-0000-4000-8000-000000000002")!,
                         title: "Starve.io", urlString: "https://starve.io/",
                         subtitle: "Survival • Crafting", symbolName: "leaf.fill",
                         accentHexStart: "65A30D", accentHexEnd: "14532D"),
                GameItem(id: UUID(uuidString: "E5000003-0000-4000-8000-000000000003")!,
                         title: "MooMoo.io", urlString: "https://moomoo.io/",
                         subtitle: "Survival • Multiplayer", symbolName: "hammer.fill",
                         accentHexStart: "D97706", accentHexEnd: "78350F"),
                GameItem(id: UUID(uuidString: "E5000003-0000-4000-8000-000000000004")!,
                         title: "Sandspiel", urlString: "https://sandspiel.club/",
                         subtitle: "Sandbox • Simulation", symbolName: "sparkles",
                         accentHexStart: "DB2777", accentHexEnd: "7E22CE")
            ]
        ),
        GameCategory(
            title: "Puzzle & Party",
            subtitle: "Brain teasers, drawing and wordplay",
            symbolName: "puzzlepiece.extension.fill",
            accentHex: "F472B6",
            games: [
                GameItem(id: UUID(uuidString: "E5000004-0000-4000-8000-000000000001")!,
                         title: "TETR.IO", urlString: "https://tetr.io/",
                         subtitle: "Puzzle • Multiplayer", symbolName: "square.grid.3x3.fill",
                         accentHexStart: "7C3AED", accentHexEnd: "312E81"),
                GameItem(id: UUID(uuidString: "E5000004-0000-4000-8000-000000000002")!,
                         title: "2048", urlString: "https://play2048.co/",
                         subtitle: "Puzzle • Numbers", symbolName: "square.grid.3x3.fill",
                         accentHexStart: "D97706", accentHexEnd: "B45309"),
                GameItem(id: UUID(uuidString: "E5000004-0000-4000-8000-000000000003")!,
                         title: "Little Alchemy 2", urlString: "https://littlealchemy2.com/",
                         subtitle: "Puzzle • Crafting", symbolName: "flask.fill",
                         accentHexStart: "0891B2", accentHexEnd: "0F766E"),
                GameItem(id: UUID(uuidString: "E5000004-0000-4000-8000-000000000004")!,
                         title: "skribbl.io", urlString: "https://skribbl.io/",
                         subtitle: "Party • Drawing", symbolName: "paintbrush.fill",
                         accentHexStart: "E11D48", accentHexEnd: "7E22CE"),
                GameItem(id: UUID(uuidString: "E5000004-0000-4000-8000-000000000005")!,
                         title: "Quick, Draw!", urlString: "https://quickdraw.withgoogle.com/",
                         subtitle: "Drawing • Guessing", symbolName: "pencil",
                         accentHexStart: "EAB308", accentHexEnd: "EA580C")
            ]
        )
    ]

    static let featuredGames: [GameItem] = [
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000001")!,
            title: "Black Rain: Last District",
            urlString: "https://blackrain-last-district-7gz.tokengremlin.chatgpt.site/",
            subtitle: "FPS • Survival",
            symbolName: "scope",
            accentHexStart: "991B1B",
            accentHexEnd: "1E293B"
        ),
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000002")!,
            title: "Krunker.io",
            urlString: "https://krunker.io",
            subtitle: "FPS • Arena",
            symbolName: "bolt.shield.fill",
            accentHexStart: "D97706",
            accentHexEnd: "7C2D12"
        ),
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000003")!,
            title: "Deadshot.io",
            urlString: "https://deadshot.io",
            subtitle: "FPS • Tactical",
            symbolName: "target",
            accentHexStart: "0F766E",
            accentHexEnd: "1E3A8A"
        ),
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000004")!,
            title: "Voxiom.io",
            urlString: "https://voxiom.io",
            subtitle: "FPS • Voxel",
            symbolName: "cube.fill",
            accentHexStart: "15803D",
            accentHexEnd: "065F46"
        ),
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000005")!,
            title: "Kirka.io",
            urlString: "https://kirka.io",
            subtitle: "FPS • Arena",
            symbolName: "flame.fill",
            accentHexStart: "7E22CE",
            accentHexEnd: "312E81"
        ),
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000006")!,
            title: "Shell Shockers",
            urlString: "https://shellshock.io",
            subtitle: "FPS • Casual",
            symbolName: "oval.portrait.fill",
            accentHexStart: "CA8A04",
            accentHexEnd: "B45309"
        ),
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000007")!,
            title: "Slow Roads",
            urlString: "https://slowroads.io",
            subtitle: "Driving • 3D",
            symbolName: "car.fill",
            accentHexStart: "0284C7",
            accentHexEnd: "3730A3"
        ),
        GameItem(
            id: UUID(uuidString: "A1000001-0000-4000-8000-000000000008")!,
            title: "1v1.LOL",
            urlString: "https://1v1.lol",
            subtitle: "Shooter • Build",
            symbolName: "hammer.fill",
            accentHexStart: "2563EB",
            accentHexEnd: "1D4ED8"
        )
    ]

    static let classicBrowserPorts: [GameItem] = [
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000001")!,
            title: "GTA: Vice City",
            urlString: "https://ported2browser.org/games/grand-theft-auto-vice-city/",
            subtitle: "Open World • Ported2Browser",
            symbolName: "car.2.fill",
            accentHexStart: "EC4899",
            accentHexEnd: "6D28D9"
        ),
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000002")!,
            title: "Counter-Strike 1.6",
            urlString: "https://play-cs.com/",
            subtitle: "FPS • Multiplayer",
            symbolName: "scope",
            accentHexStart: "CA8A04",
            accentHexEnd: "1E293B"
        ),
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000003")!,
            title: "DOOM",
            urlString: "https://dos.zone/doom",
            subtitle: "FPS • DOS.Zone",
            symbolName: "flame.fill",
            accentHexStart: "B91C1C",
            accentHexEnd: "450A0A"
        ),
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000004")!,
            title: "Quake",
            urlString: "https://dos.zone/quake",
            subtitle: "FPS • Arena",
            symbolName: "bolt.fill",
            accentHexStart: "78350F",
            accentHexEnd: "1C1917"
        ),
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000005")!,
            title: "Duke Nukem 3D",
            urlString: "https://dos.zone/duke-nukem",
            subtitle: "FPS • Classic",
            symbolName: "sun.max.fill",
            accentHexStart: "EA580C",
            accentHexEnd: "7C2D12"
        ),
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000006")!,
            title: "Wolfenstein 3D",
            urlString: "https://dos.zone/wolfenstein",
            subtitle: "FPS • Retro",
            symbolName: "shield.lefthalf.filled",
            accentHexStart: "334155",
            accentHexEnd: "0F172A"
        ),
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000007")!,
            title: "Minecraft Classic",
            urlString: "https://classic.minecraft.net/",
            subtitle: "Sandbox • WebGL",
            symbolName: "cube.transparent.fill",
            accentHexStart: "16A34A",
            accentHexEnd: "14532D"
        ),
        GameItem(
            id: UUID(uuidString: "C3000001-0000-4000-8000-000000000008")!,
            title: "Tomb Raider (OpenLara)",
            urlString: "https://xproger.info/projects/OpenLara/",
            subtitle: "Action • 3D WebGL",
            symbolName: "figure.climbing",
            accentHexStart: "0369A1",
            accentHexEnd: "1E3A8A"
        )
    ]

    static let browserPortDirectories: [GameItem] = [
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000001")!,
            title: "Ported2Browser",
            urlString: "https://ported2browser.org/",
            subtitle: "300+ Browser Ports",
            symbolName: "square.stack.3d.up.fill",
            accentHexStart: "7C3AED",
            accentHexEnd: "2563EB"
        ),
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000002")!,
            title: "DOS.Zone",
            urlString: "https://dos.zone/",
            subtitle: "JS-DOS • Classic PC",
            symbolName: "terminal.fill",
            accentHexStart: "059669",
            accentHexEnd: "064E3B"
        ),
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000003")!,
            title: "Emupedia",
            urlString: "https://emupedia.net/",
            subtitle: "Retro OS & Web Ports",
            symbolName: "desktopcomputer",
            accentHexStart: "0284C7",
            accentHexEnd: "1E40AF"
        ),
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000004")!,
            title: "ClassicReload",
            urlString: "https://classicreload.com/",
            subtitle: "6,000+ Retro PC Games",
            symbolName: "clock.arrow.circlepath",
            accentHexStart: "D97706",
            accentHexEnd: "92400E"
        ),
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000005")!,
            title: "PlayClassic.games",
            urlString: "https://playclassic.games/",
            subtitle: "MS-DOS • Retro PC",
            symbolName: "opticaldisc.fill",
            accentHexStart: "E11D48",
            accentHexEnd: "881337"
        ),
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000006")!,
            title: "Internet Archive MS-DOS",
            urlString: "https://archive.org/details/softwarelibrary_msdos_games",
            subtitle: "Classic PC Archive",
            symbolName: "building.columns.fill",
            accentHexStart: "475569",
            accentHexEnd: "1E293B"
        ),
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000007")!,
            title: "PlayDOSGames",
            urlString: "https://www.playdosgames.com/",
            subtitle: "Instant DOS Games",
            symbolName: "play.rectangle.fill",
            accentHexStart: "4F46E5",
            accentHexEnd: "312E81"
        ),
        GameItem(
            id: UUID(uuidString: "D4000001-0000-4000-8000-000000000008")!,
            title: "XT-DOS",
            urlString: "https://xtdos.com/",
            subtitle: "Lightweight DOS Hub",
            symbolName: "cpu.fill",
            accentHexStart: "0D9488",
            accentHexEnd: "134E4A"
        )
    ]

    static let gamingPortals: [GameItem] = [
        GameItem(
            id: UUID(uuidString: "B2000001-0000-4000-8000-000000000001")!,
            title: "CrazyGames",
            urlString: "https://www.crazygames.com",
            subtitle: "WebGL Portal",
            symbolName: "sparkles",
            accentHexStart: "6D28D9",
            accentHexEnd: "4C1D95"
        ),
        GameItem(
            id: UUID(uuidString: "B2000001-0000-4000-8000-000000000002")!,
            title: "Poki",
            urlString: "https://poki.com",
            subtitle: "Browser Games",
            symbolName: "gamecontroller.fill",
            accentHexStart: "0891B2",
            accentHexEnd: "0E7490"
        ),
        GameItem(
            id: UUID(uuidString: "B2000001-0000-4000-8000-000000000003")!,
            title: "itch.io Web Games",
            urlString: "https://itch.io/games/platform-web",
            subtitle: "Indie Web Games",
            symbolName: "puzzlepiece.extension.fill",
            accentHexStart: "E11D48",
            accentHexEnd: "881337"
        ),
        GameItem(
            id: UUID(uuidString: "B2000001-0000-4000-8000-000000000004")!,
            title: "GeForce NOW",
            urlString: "https://play.geforcenow.com",
            subtitle: "Cloud Gaming",
            symbolName: "cloud.bolt.fill",
            accentHexStart: "4D7C0F",
            accentHexEnd: "14532D"
        )
    ]
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
