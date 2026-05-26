import SwiftUI

@main
struct TailnetMacSampleApp: App {
    var body: some Scene {
        WindowGroup {
            MacContentView()
                .frame(minWidth: 520, minHeight: 360)
        }
    }
}
