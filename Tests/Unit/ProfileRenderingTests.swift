import ScoutDesignSystem
import ScoutDomain
import SwiftUI
import XCTest
@testable import ScoutFeatures

@MainActor
final class ProfileRenderingTests: XCTestCase {
    func testPinnedBuilderScreensRenderAtCompactWidthWithAccessibleType() async throws {
        let actor = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"))
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        let snapshot = try XCTUnwrap(model.snapshot)
        for section in ProfileSection.allCases {
            let node = try XCTUnwrap(snapshot.screens[section])
            let content = ProfileComponentFactory(node: node, model: model, photos: [:], dayRanges: .constant([]), action: { _, _, _ in })
                .frame(width: 375).background(ScoutTheme.canvas).environment(\.dynamicTypeSize, .accessibility1)
            let image = try XCTUnwrap(ImageRenderer(content: content).uiImage, section.rawValue)
            XCTAssertEqual(image.size.width, 375)
            XCTAssertGreaterThan(image.size.height, 200)
            let attachment = XCTAttachment(image: image); attachment.name = "Profile-" + section.rawValue
            attachment.lifetime = .keepAlways; add(attachment)
        }
        let day = try XCTUnwrap(snapshot.days[1])
        let content = ProfileComponentFactory(node: day, model: model, photos: [:], dayRanges: .constant([.init(startMinute: 1080, endMinute: 1200)]), action: { _, _, _ in })
            .frame(width: 375).background(ScoutTheme.canvas)
        XCTAssertNotNil(ImageRenderer(content: content).uiImage)
        model.clear()
    }
}
