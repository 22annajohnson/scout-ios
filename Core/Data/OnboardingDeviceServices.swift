import CoreLocation
import Foundation
import ImageIO
import ScoutDomain
import UniformTypeIdentifiers

/// Requests foreground permission only; precise coordinates are rounded before leaving this adapter.
@MainActor public final class OnboardingLocationService: NSObject, OnboardingLocationProviding, @preconcurrency CLLocationManagerDelegate {
    private var manager = CLLocationManager()
    private var pending: CheckedContinuation<OnboardingArea, Error>?
    private var timeout: Task<Void, Never>?
    private var generation = UUID()
    public override init() {
        super.init(); manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    }
    public func requestArea() async throws -> OnboardingArea {
        guard pending == nil else { throw OnboardingDeviceFailure.unavailable }
        manager.delegate = nil
        manager = CLLocationManager(); manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        let request = UUID(); generation = request
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending = continuation
                timeout = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled else { return }
                    guard self?.generation == request else { return }
                    self?.finish(.failure(OnboardingDeviceFailure.unavailable))
                }
                authorize()
            }
        } onCancel: { Task { @MainActor [weak self] in
            guard self?.generation == request else { return }
            self?.finish(.failure(CancellationError()))
        } }
    }
    private func authorize() {
        guard pending != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        case .denied, .restricted: finish(.failure(OnboardingDeviceFailure.denied))
        @unknown default: finish(.failure(OnboardingDeviceFailure.unavailable))
        }
    }
    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { if manager === self.manager { authorize() } }
    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === self.manager else { return }
        finish(.failure(OnboardingDeviceFailure.unavailable))
    }
    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager, pending != nil, let location = locations.last, location.horizontalAccuracy >= 0 else { return }
        finish(.success(OnboardingArea(
            latitude: (location.coordinate.latitude * 100).rounded() / 100,
            longitude: (location.coordinate.longitude * 100).rounded() / 100)))
    }

    private func finish(_ result: Result<OnboardingArea, Error>) {
        let continuation = pending; pending = nil
        timeout?.cancel(); timeout = nil
        manager.stopUpdatingLocation()
        continuation?.resume(with: result)
    }
}

/// Re-encodes a bounded thumbnail; source GPS/EXIF metadata is never copied into upload bytes.
public actor OnboardingPhotoProcessor: OnboardingPhotoPreparing {
    public init() {}
    public func prepare(_ data: Data) async throws -> Data {
        try Task.checkCancellation()
        guard data.count <= 20_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1024
              ] as CFDictionary) else { throw OnboardingDeviceFailure.invalidPhoto }
        try Task.checkCancellation()
        let image = try Self.opaqueThumbnail(thumbnail)
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw OnboardingDeviceFailure.invalidPhoto
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination), result.length <= 2_000_000 else { throw OnboardingDeviceFailure.invalidPhoto }
        try Task.checkCancellation()
        return result as Data
    }

    static func opaqueThumbnail(_ thumbnail: CGImage) throws -> CGImage {
        switch thumbnail.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return thumbnail
        default: break
        }
        // Flatten only the downsized image. JPEG cannot represent transparency.
        guard let context = CGContext(data: nil, width: thumbnail.width, height: thumbnail.height,
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw OnboardingDeviceFailure.invalidPhoto }
        let bounds = CGRect(x: 0, y: 0, width: thumbnail.width, height: thumbnail.height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(bounds)
        context.draw(thumbnail, in: bounds)
        guard let image = context.makeImage() else { throw OnboardingDeviceFailure.invalidPhoto }
        return image
    }
}
