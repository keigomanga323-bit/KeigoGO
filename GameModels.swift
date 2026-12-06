import Foundation
import CoreLocation
import SwiftUI

enum SpotRarity: String, Codable, CaseIterable {
    case common = "コモン"
    case rare = "レア"
    case epic = "エピック"
    case legendary = "レジェンド"

    var color: Color {
        switch self {
        case .common: return .teal
        case .rare: return .blue
        case .epic: return .purple
        case .legendary: return .orange
        }
    }

    var xpReward: Int {
        switch self {
        case .common: return 25
        case .rare: return 60
        case .epic: return 150
        case .legendary: return 400
        }
    }

    var scoreReward: Int {
        switch self {
        case .common: return 100
        case .rare: return 300
        case .epic: return 800
        case .legendary: return 2500
        }
    }
}

struct TreasureItem: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let symbolName: String
    let rarity: SpotRarity
    let description: String

    static let catalog: [TreasureItem] = [
        TreasureItem(
            id: "emerald_shard",
            name: "翠緑の結晶",
            symbolName: "diamond.fill",
            rarity: .common,
            description: "街角のエネルギーが集まってできた小さな結晶。"
        ),
        TreasureItem(
            id: "rusty_compass",
            name: "旅人の羅針盤",
            symbolName: "safari.fill",
            rarity: .common,
            description: "かつての冒険者が落とした古い方位磁針。"
        ),
        TreasureItem(
            id: "echo_shell",
            name: "記憶の貝殻",
            symbolName: "waveform.circle.fill",
            rarity: .common,
            description: "耳を当てると街のざわめきが微かに聞こえる。"
        ),
        TreasureItem(
            id: "azure_prism",
            name: "蒼穹のプリズム",
            symbolName: "prism.fill",
            rarity: .rare,
            description: "太陽の光を七色に分解する美しい鉱石。"
        ),
        TreasureItem(
            id: "starlight_lantern",
            name: "星灯りのランタン",
            symbolName: "lantern.fill",
            rarity: .rare,
            description: "夜道でもほんのり青白く輝き続ける不思議な灯火。"
        ),
        TreasureItem(
            id: "chrono_gear",
            name: "刻の歯車",
            symbolName: "gearshape.2.fill",
            rarity: .epic,
            description: "精密に噛み合う黄金色の歯車。微かに時を刻んでいる。"
        ),
        TreasureItem(
            id: "aether_feather",
            name: "蒼翼の羽根",
            symbolName: "wind",
            rarity: .epic,
            description: "風を纏い、持つ者の足取りを軽くする伝説の羽。"
        ),
        TreasureItem(
            id: "solar_crown",
            name: "太陽王の冠",
            symbolName: "crown.fill",
            rarity: .legendary,
            description: "最も高いエネルギー反応を示す場所でのみ発見される至宝。"
        )
    ]

    static func randomItem(for rarity: SpotRarity) -> TreasureItem {
        let filtered = catalog.filter { $0.rarity == rarity }
        return filtered.randomElement() ?? catalog[0]
    }
}

struct MapSpot: Identifiable {
    let id: UUID
    let placeName: String
    let item: TreasureItem
    let coordinate: CLLocationCoordinate2D
    let spawnedAt: Date
    let expiresAt: Date
    let aiReason: String?
    let isPasoStop: Bool

    var location: CLLocation {
        CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    var isExpired: Bool {
        Date() >= expiresAt
    }

    var remainingSeconds: Int {
        max(0, Int(expiresAt.timeIntervalSinceNow))
    }
}

struct SpotEvaluationResult: Equatable {
    let isApproved: Bool
    let reason: String
    let suggestedRarity: SpotRarity
    let isTestBypass: Bool
}

struct PlayerStats: Codable {
    var totalScore: Int = 0
    var xp: Int = 0
    var collectedCounts: [String: Int] = [:]
    var totalCollected: Int = 0

    var level: Int {
        max(1, (xp / 200) + 1)
    }

    var currentLevelXP: Int {
        xp % 200
    }

    var xpForNextLevel: Int {
        200
    }

    var levelProgress: Double {
        Double(currentLevelXP) / Double(xpForNextLevel)
    }

    var uniqueItemsCount: Int {
        collectedCounts.keys.count
    }
}
