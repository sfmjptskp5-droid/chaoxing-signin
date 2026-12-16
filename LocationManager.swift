import CoreLocation
import Foundation

/// 一次性定位：位置签到时取当前经纬度，并反查地址文本。
final class LocationManager: NSObject, CLLocationManagerDelegate {
    static let shared = LocationManager()

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?

    override private init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    func currentLocation() async throws -> CLLocation {
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted {
            throw ChaoxingError.locationUnavailable(
                "定位权限未开启，请在系统设置中允许本 App 使用位置"
            )
        }
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            manager.requestLocation()
        }
    }

    /// 反查地址文本，失败时返回空字符串（原项目 address 可为空提交）。
    func addressText(for location: CLLocation) async -> String {
        let geocoder = CLGeocoder()
        guard let placemarks = try? await geocoder.reverseGeocodeLocation(location),
              let placemark = placemarks.first else {
            return ""
        }
        let parts = [
            placemark.administrativeArea,
            placemark.locality,
            placemark.subLocality,
            placemark.thoroughfare,
            placemark.subThoroughfare,
            placemark.name,
        ].compactMap { $0 }
        var seen = Set<String>()
        return parts.filter { seen.insert($0).inserted }.joined()
    }

    func locationManager(
        _ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]
    ) {
        guard let location = locations.last else { return }
        continuation?.resume(returning: location)
        continuation = nil
    }

    func locationManager(
        _ manager: CLLocationManager, didFailWithError error: Error
    ) {
        continuation?.resume(
            throwing: ChaoxingError.locationUnavailable(
                "定位失败：\(error.localizedDescription)"
            )
        )
        continuation = nil
    }
}
