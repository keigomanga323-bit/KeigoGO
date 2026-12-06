import Foundation
import CoreLocation
import MapKit
import Observation
import UIKit

@Observable
final class GameViewModel {
    var spots: [MapSpot] = []
    var selectedSpotID: UUID?
    var stats: PlayerStats
    var lastCollectedBanner: String?
    var didLevelUp: Bool = false
    var isScanningAI: Bool = false
    var lastEvaluation: SpotEvaluationResult?

    let aiEvaluator = AISpotEvaluator()

    /// 回収可能な半径（メートル）
    let collectRadiusMeters: CLLocationDistance = 50.0
    /// スポット生成半径（メートル）
    let spawnMinRadius: Double = 35.0
    let spawnMaxRadius: Double = 320.0
    let maxActiveSpots: Int = 8

    private let statsStorageKey = "treasure_radar_player_stats_v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: statsStorageKey),
           let decoded = try? JSONDecoder().decode(PlayerStats.self, from: data) {
            self.stats = decoded
        } else {
            self.stats = PlayerStats()
        }
    }

    func saveStats() {
        if let data = try? JSONEncoder().encode(stats) {
            UserDefaults.standard.set(data, forKey: statsStorageKey)
        }
    }

    func resetStats() {
        stats = PlayerStats()
        saveStats()
    }

    /// 期限切れスポットを除去し、不足分を現在地周辺に生成
    func refreshSpots(around location: CLLocation, forceRegenerate: Bool = false) {
        if forceRegenerate {
            spots.removeAll()
        } else {
            spots.removeAll { $0.isExpired }
        }

        let needed = maxActiveSpots - spots.count
        guard needed > 0 else { return }

        for index in 0..<needed {
            let minR = (spots.isEmpty && index == 0) ? 25.0 : spawnMinRadius
            let maxR = (spots.isEmpty && index == 0) ? 70.0 : spawnMaxRadius
            let spot = makeRandomSpot(around: location, minMeters: minR, maxMeters: maxR)
            spots.append(spot)
        }
    }

    /// MapKitの周辺施設を検索し、AIでふさわしい場所をパソストップとして認識・配置
    @MainActor
    func scanNearbyPlacesWithAI(around location: CLLocation) async {
        isScanningAI = true
        defer { isScanningAI = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "公園 駅 カフェ 神社"
        request.region = MKCoordinateRegion(
            center: location.coordinate,
            latitudinalMeters: 700,
            longitudinalMeters: 700
        )

        let search = MKLocalSearch(request: request)
        guard let response = try? await search.start() else {
            refreshSpots(around: location)
            return
        }

        var addedCount = 0
        for mapItem in response.mapItems.prefix(6) {
            guard let name = mapItem.name,
                  let coord = mapItem.placemark.location?.coordinate else { continue }

            let result = await aiEvaluator.evaluate(
                placeName: name,
                category: mapItem.pointOfInterestCategory?.rawValue ?? "",
                coordinate: coord
            )

            if result.isApproved {
                let item = TreasureItem.randomItem(for: result.suggestedRarity)
                let now = Date()
                let spot = MapSpot(
                    id: UUID(),
                    placeName: name,
                    item: item,
                    coordinate: coord,
                    spawnedAt: now,
                    expiresAt: now.addingTimeInterval(600),
                    aiReason: result.reason,
                    isPasoStop: true
                )
                spots.append(spot)
                addedCount += 1
            }
        }

        if addedCount > 0 {
            lastCollectedBanner = "AIが周辺のパソストップを \(addedCount) 件認識しました！"
        } else {
            refreshSpots(around: location)
        }
    }

    /// ユーザーが指定した場所をAIで審査し、許可されたらパソストップとしてマップに追加
    @MainActor
    func submitPasoStopCandidate(
        name: String,
        note: String,
        near playerLocation: CLLocation
    ) async -> SpotEvaluationResult {
        let offsetCoord = offsetCoordinate(from: playerLocation.coordinate, metersNorth: 18, metersEast: 12)
        let result = await aiEvaluator.evaluate(
            placeName: name,
            note: note,
            coordinate: offsetCoord
        )
        lastEvaluation = result

        if result.isApproved {
            let item = TreasureItem.randomItem(for: result.suggestedRarity)
            let now = Date()
            let spot = MapSpot(
                id: UUID(),
                placeName: name.trimmingCharacters(in: .whitespacesAndNewlines),
                item: item,
                coordinate: offsetCoord,
                spawnedAt: now,
                expiresAt: now.addingTimeInterval(900),
                aiReason: result.reason,
                isPasoStop: true
            )
            spots.insert(spot, at: 0)
            selectedSpotID = spot.id
            lastCollectedBanner = "パソストップ「\(spot.placeName)」が認定されました！"

            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        } else {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.warning)
        }

        return result
    }

    func distance(from playerLocation: CLLocation?, to spot: MapSpot) -> CLLocationDistance? {
        guard let playerLocation else { return nil }
        return playerLocation.distance(from: spot.location)
    }

    func canCollect(_ spot: MapSpot, from playerLocation: CLLocation?) -> Bool {
        guard let dist = distance(from: playerLocation, to: spot) else { return false }
        return dist <= collectRadiusMeters
    }

    func nearestSpot(to playerLocation: CLLocation?) -> MapSpot? {
        guard let playerLocation else { return spots.first }
        return spots.min {
            playerLocation.distance(from: $0.location) < playerLocation.distance(from: $1.location)
        }
    }

    func targetSpot(for playerLocation: CLLocation?) -> MapSpot? {
        if let selectedSpotID, let found = spots.first(where: { $0.id == selectedSpotID }) {
            return found
        }
        return nearestSpot(to: playerLocation)
    }

    func collect(_ spot: MapSpot, from playerLocation: CLLocation?) {
        guard canCollect(spot, from: playerLocation) else { return }

        let oldLevel = stats.level
        stats.totalScore += spot.item.scoreReward
        stats.xp += spot.item.xpReward
        stats.totalCollected += 1
        stats.collectedCounts[spot.item.id, default: 0] += 1
        saveStats()

        didLevelUp = stats.level > oldLevel
        lastCollectedBanner = "\(spot.item.name)（\(spot.item.rarity.rawValue)）をゲット！ +\(spot.item.scoreReward)pt"

        spots.removeAll { $0.id == spot.id }
        if selectedSpotID == spot.id {
            selectedSpotID = nil
        }

        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        if let playerLocation {
            refreshSpots(around: playerLocation)
        }
    }

    private func makeRandomSpot(
        around center: CLLocation,
        minMeters: Double,
        maxMeters: Double
    ) -> MapSpot {
        let distance = Double.random(in: minMeters...maxMeters)
        let bearing = Double.random(in: 0..<(2 * .pi))

        let coord = offsetCoordinate(
            from: center.coordinate,
            metersNorth: distance * cos(bearing),
            metersEast: distance * sin(bearing)
        )

        let rarity = rollRarity()
        let item = TreasureItem.randomItem(for: rarity)
        let now = Date()
        let lifetime = TimeInterval(Int.random(in: 180...420))

        return MapSpot(
            id: UUID(),
            placeName: "野生の\(item.name)",
            item: item,
            coordinate: coord,
            spawnedAt: now,
            expiresAt: now.addingTimeInterval(lifetime),
            aiReason: nil,
            isPasoStop: false
        )
    }

    private func offsetCoordinate(
        from origin: CLLocationCoordinate2D,
        metersNorth: Double,
        metersEast: Double
    ) -> CLLocationCoordinate2D {
        let earthRadius = 6_371_000.0
        let dLat = (metersNorth / earthRadius) * (180.0 / .pi)
        let dLon = (metersEast / (earthRadius * cos(origin.latitude * .pi / 180.0))) * (180.0 / .pi)
        return CLLocationCoordinate2D(
            latitude: origin.latitude + dLat,
            longitude: origin.longitude + dLon
        )
    }

    private func rollRarity() -> SpotRarity {
        let roll = Int.random(in: 1...100)
        switch roll {
        case 1...55: return .common
        case 56...85: return .rare
        case 86...97: return .epic
        default: return .legendary
        }
    }
}
