import ScoutFeatures
import SwiftUI

@main
struct ScoutApp: App {
    private let dependencies = AppDependencies.live()

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--swipe-fixture") {
                SwipePreview()
            } else {
                dependencies.makeScreenHost()
            }
            #else
            dependencies.makeScreenHost()
            #endif
        }
    }
}
