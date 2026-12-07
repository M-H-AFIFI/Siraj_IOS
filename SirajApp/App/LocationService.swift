import CoreLocation
import Foundation
import Observation
import SirajCore

@MainActor
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    var isLocating = false
    var errorKey: String?
    var isPermissionDenied = false

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Place?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        refreshPermissionState()
    }

    var isLocationAuthorized: Bool {
        let status = manager.authorizationStatus
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }

    func refreshPermissionState() {
        let status = manager.authorizationStatus
        isPermissionDenied = (status == .denied || status == .restricted)
    }

    func requestCurrentPlace() async -> Place? {
        errorKey = nil
        isPermissionDenied = false
        finish(with: nil)
        isLocating = true
        defer { isLocating = false }

        return await withCheckedContinuation { cont in
            self.continuation = cont
            switch manager.authorizationStatus {
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            case .authorizedWhenInUse, .authorizedAlways:
                manager.requestLocation()
            case .denied, .restricted:
                self.isPermissionDenied = true
                self.errorKey = "location_permission_needed_title"
                self.finish(with: nil)
            @unknown default:
                self.finish(with: nil)
            }
        }
    }

    private func finish(with place: Place?) {
        let pending = continuation
        continuation = nil
        pending?.resume(returning: place)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.isPermissionDenied = (status == .denied || status == .restricted)
            guard self.continuation != nil else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                self.isPermissionDenied = true
                self.errorKey = "location_permission_needed_title"
                self.finish(with: nil)
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.first else {
            Task { @MainActor in self.finish(with: nil) }
            return
        }
        let coord = loc.coordinate
        Task { @MainActor in
            let geocoder = CLGeocoder()
            let placemark = try? await geocoder.reverseGeocodeLocation(loc).first
            let zoneId = Zones.plausibleZoneId(
                preferred: placemark?.timeZone?.identifier,
                latitude: coord.latitude,
                longitude: coord.longitude,
                now: Date()
            )
            let country = placemark?.isoCountryCode ?? Zones.countryOf(zoneId)
            let nearest = Cities.nearest(latitude: coord.latitude, longitude: coord.longitude)
            let cityName = placemark?.locality ?? placemark?.administrativeArea ?? nearest?.name ?? "My Location"
            let place = Place(
                latitude: coord.latitude,
                longitude: coord.longitude,
                cityName: cityName,
                cityNameAr: nearest?.nameAr,
                timeZoneId: zoneId,
                countryCode: country
            )
            self.finish(with: place)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.errorKey = "error_title"
            self.finish(with: nil)
        }
    }
}
