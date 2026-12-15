import ScoutFeatures
import SwiftUI

#if DEBUG
import ScoutDesignSystem

private struct BioEditorPreview: View {
    @State private var bio = ""
    var body: some View {
        ScrollView {
            ScoutProfileTextArea(label: "About you", placeholder: "Your bio", helper: "", text: $bio)
                .padding(24)
        }.background(ScoutTheme.canvas)
    }
}
#endif

@main
struct ScoutApp: App {
    private let dependencies = AppDependencies.live()

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--swipe-fixture") {
                SwipePreview()
            } else if ProcessInfo.processInfo.arguments.contains("--bio-editor-fixture") {
                BioEditorPreview()
            } else {
                dependencies.makeScreenHost()
            }
            #else
            dependencies.makeScreenHost()
            #endif
        }
    }
}
