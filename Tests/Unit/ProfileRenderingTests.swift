import ScoutDesignSystem
import ScoutDomain
import SwiftUI
import XCTest
@testable import ScoutFeatures

@MainActor
final class ProfileRenderingTests: XCTestCase {
    func testBackendSurfaceOverridesVisiblyChangeBoundControls() async throws {
        let actor = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let data = try ContractTestSupport.fixture("profile-builder")
        let original = try ProfileSnapshot.decode(data, userID: actor)
        let targets: Set<String> = ["ProfilePhotoManager", "ProfileChoiceGroup", "ProfileLocation", "AvailabilityTimeZone", "AvailabilityDayRow", "AvailabilityRangeBar", "AvailabilityRangeEditor"]
        func restyle(_ raw: Any) -> Any {
            if var value = raw as? [String: Any] {
                for key in Array(value.keys) { value[key] = restyle(value[key]!) }
                if let item = value["item"] as? String, targets.contains(item) {
                    value["presentation"] = ["foreground": "accent.mint", "background": "surface.elevated", "border": "border.glass", "spacing": 24, "alignment": "trailing", "padding": ["top": 20, "trailing": 20, "bottom": 20, "leading": 20]]
                }
                return value
            }
            if let list = raw as? [Any] { return list.map(restyle) }
            return raw
        }
        let alternate = try ProfileSnapshot.decode(JSONSerialization.data(withJSONObject: restyle(JSONSerialization.jsonObject(with: data))), userID: actor)
        let model = ProfileModel(provider: try ProfileTestProvider(data: data), store: ProfileMemoryStore())
        await model.load(userID: actor)
        func render(_ node: ProfileNode) throws -> Data {
            let view = ProfileComponentFactory(node: node, model: model, photos: [:], dayRanges: .constant([.init(startMinute: 1080, endMinute: 1200)]), action: { _, _, _ in }).frame(width: 375).background(ScoutTheme.canvas)
            return try XCTUnwrap(ImageRenderer(content: view).uiImage?.pngData())
        }
        for section in [ProfileSection.photosBio, .game, .location, .availability] {
            XCTAssertNotEqual(try render(original.screens[section]!), try render(alternate.screens[section]!))
        }
        XCTAssertNotEqual(try render(original.days[1]!), try render(alternate.days[1]!))
        model.clear()
    }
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
