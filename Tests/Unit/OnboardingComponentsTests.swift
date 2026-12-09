import ScoutDesignSystem
import SwiftUI
import UIKit
import XCTest

final class OnboardingComponentsTests: XCTestCase {
    @MainActor func testOnboardingComponentsRenderAtCompactWidthAndLargeType() throws {
        let content = VStack(spacing: 20) {
            ScoutNavigationHeader(logoSize: .onboarding, caption: "", backLabel: "Previous step") {}
            ScoutNavigationHeader(logoSize: .authentication, caption: "A longer server supplied caption that wraps", style: .init(alignment: .trailing)) {}
            ScoutChoiceCard(title: "Pickleball", detail: "Start here. Find your next good game.", status: "SELECTED ✓", selected: true, available: true) {}
            ScoutChoiceCard(title: "Tennis", detail: "Next up. We’ll keep you posted.", status: "COMING SOON", selected: false, available: false) {}
            ScoutPhotoPickerCard(title: "A face to the name.", detail: "One photo is plenty to start. Or skip it for now.", accessibilityText: "No photo selected")
        }.padding(24).frame(width: 375).background(ScoutTheme.canvas).environment(\.dynamicTypeSize, .accessibility1)
        let renderer = ImageRenderer(content: content)
        let image = try XCTUnwrap(renderer.uiImage)
        XCTAssertGreaterThan(image.size.height, 500)
        XCTAssertEqual(image.size.width, 375)
    }
}
