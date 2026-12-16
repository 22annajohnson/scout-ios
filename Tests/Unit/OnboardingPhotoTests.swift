import CoreGraphics
import Foundation
import ImageIO
@testable import ScoutData
import ScoutDomain
@testable import ScoutFeatures
import UniformTypeIdentifiers
import XCTest

final class OnboardingPhotoTests: XCTestCase {
    @MainActor
    func testPhotoTransferWaitsForDismissalAndClearsCancelledSelection() async throws {
        var transfer = PhotoTransfer()
        let bytes = Data([0xff, 0xd8, 0xff, 0xd9])
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.jpeg.identifier, visibility: .all) { complete in
            complete(bytes, nil)
            return nil
        }
        transfer.finish(provider)
        XCTAssertNil(transfer.ready)
        transfer.didDismiss()
        let request = transfer.request
        let result = try await PhotoTransfer.read(XCTUnwrap(transfer.take()))
        XCTAssertNil(transfer.take())
        XCTAssertEqual(transfer.request, request)
        XCTAssertEqual(result, bytes)
        transfer.finish(nil)
        transfer.didDismiss()
        XCTAssertNil(transfer.ready)
        XCTAssertEqual(transfer.request, request)
        transfer.finish(provider)
        transfer.didDismiss()
        XCTAssertEqual(transfer.request, request + 1)
    }

    func testAlphaIsRemovedBeforeJPEGEncodingAndOpaquePixelsNeedNoRedraw() async throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 768, height: 1024, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(gray: 0, alpha: 0.5)
        context.fill(CGRect(x: 0, y: 0, width: 768, height: 1024))
        let source = try XCTUnwrap(context.makeImage())
        let opaque = try OnboardingPhotoProcessor.opaqueThumbnail(source)
        XCTAssertEqual(opaque.alphaInfo, .noneSkipLast)
        XCTAssertTrue(try OnboardingPhotoProcessor.opaqueThumbnail(opaque) === opaque)
        let input = NSMutableData()
        let writer = try XCTUnwrap(CGImageDestinationCreateWithData(input, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(writer, source, nil)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        let jpeg = try await OnboardingPhotoProcessor().prepare(input as Data)
        let decoded = try XCTUnwrap(CGImageSourceCreateWithData(jpeg as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(decoded) as String?, UTType.jpeg.identifier)
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        XCTAssertEqual(image.width, 768)
        XCTAssertEqual(image.height, 1024)
    }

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
