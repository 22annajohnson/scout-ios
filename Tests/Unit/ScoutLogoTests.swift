import ScoutDesignSystem
import SwiftUI
import XCTest

final class ScoutLogoTests: XCTestCase {
    @MainActor
    func testVectorRendersAtMinimumAndBothHeaderSizesWithoutTinting() throws {
        for size in ScoutLogo.Size.allCases {
            let renderer = ImageRenderer(content: ScoutLogo(size: size).foregroundStyle(.red))
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size.width, size.rawValue, accuracy: 1)
            XCTAssertEqual(image.size.height, size.rawValue * 269 / 1088, accuracy: 1)
            let cgImage = try XCTUnwrap(image.cgImage)
            let width = cgImage.width, height = cgImage.height
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            let opaque = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 3] == 255 }
            XCTAssertGreaterThan(opaque.count, width * height / 5, "Artwork must remain visible at \(size)")
            for index in opaque {
                XCTAssertEqual(Int(pixels[index]), 82, accuracy: 3)
                XCTAssertEqual(Int(pixels[index + 1]), 226, accuracy: 3)
                XCTAssertEqual(Int(pixels[index + 2]), 162, accuracy: 3)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Approved wordmark \(Int(size.rawValue)) points"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
