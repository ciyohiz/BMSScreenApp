import SwiftUI

@main
struct BMSScreenApp: App {
    @StateObject private var central = BLECentral()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(central)
        }
    }
}
