import SwiftUI

@main
struct MicBridgeiPadApp: App {
    @StateObject private var sender = MicrophoneSender()

    var body: some Scene {
        WindowGroup {
            ContentView(sender: sender)
        }
    }
}
