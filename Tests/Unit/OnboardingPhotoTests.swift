import CoreGraphics
import Foundation
import ImageIO
import ScoutData
import ScoutDomain
import UniformTypeIdentifiers
import XCTest

final class OnboardingPhotoTests: XCTestCase {
    func testPhotoIsDownsampledAndLocationMetadataIsRemoved() async throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 2400, height: 1600, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.7, blue: 0.4, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1600))
        let sourceImage = try XCTUnwrap(context.makeImage())
        let original = NSMutableData()
        let writer = try XCTUnwrap(CGImageDestinationCreateWithData(original, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(writer, sourceImage, [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 40.12345,
            kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 70.12345, kCGImagePropertyGPSLongitudeRef: "W"]] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        let result = try await OnboardingPhotoProcessor().prepare(original as Data)
        XCTAssertLessThanOrEqual(result.count, 2_000_000)
        let decoded = try XCTUnwrap(CGImageSourceCreateWithData(result as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        XCTAssertEqual(max(image.width, image.height), 1024)
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(decoded, 0, nil) as? [String: Any])
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary as String])
        XCTAssertEqual(CGImageSourceGetType(decoded) as String?, UTType.jpeg.identifier)
    }
    func testInvalidAndOversizedPhotosFailBeforeUpload() async {
        for bytes in [Data("invalid".utf8), Data(count: 20_000_001)] {
            do { _ = try await OnboardingPhotoProcessor().prepare(bytes); XCTFail("Invalid photo accepted") }
            catch { XCTAssertEqual(error as? OnboardingDeviceFailure, .invalidPhoto) }
        }
    }
}
