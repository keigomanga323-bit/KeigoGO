import Foundation
import CoreLocation
import Observation

@Observable
final class LocationManager: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    var realLocation: CLLocation?
    var simulatedLocation: CLLocation?
    var isSimulationMode: Bool = false
    var locationError: String?

    /// ゲーム内で使用する現在地（シミュレーションモード時は仮想位置を優先）
    var effectiveLocation: CLLocation? {
        if isSimulationMode, let simulatedLocation {
            return simulatedLocation
        }
        return realLocation ?? simulatedLocation
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 3
        authorizationStatus = manager.authorizationStatus
    }

    func requestPermission() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    func startUpdating() {
        manager.startUpdatingLocation()
    }

    func enableSimulationFallbackIfNeeded() {
        if effectiveLocation == nil {
            // デフォルトのテスト座標（名古屋・蟹江周辺 / 任意の座標）
            simulatedLocation = CLLocation(latitude: 35.1380, longitude: 136.7900)
            isSimulationMode = true
        }
    }

    func moveSimulatedLocation(to coordinate: CLLocationCoordinate2D) {
        simulatedLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        isSimulationMode = true
    }

    func moveSimulatedBy(metersNorth: Double, metersEast: Double) {
        guard let current = effectiveLocation else { return }
        let earthRadius = 6_371_000.0
        let dLat = (metersNorth / earthRadius) * (180.0 / .pi)
        let dLon = (metersEast / (earthRadius * cos(current.coordinate.latitude * .pi / 180.0))) * (180.0 / .pi)
        simulatedLocation = CLLocation(
            latitude: current.coordinate.latitude + dLat,
            longitude: current.coordinate.longitude + dLon
        )
        isSimulationMode = true
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
            locationError = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        realLocation = latest
        locationError = nil
        if !isSimulationMode {
            simulatedLocation = latest
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationError = error.localizedDescription
    }
}
