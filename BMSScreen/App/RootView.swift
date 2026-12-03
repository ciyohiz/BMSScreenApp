import SwiftUI

struct RootView: View {
    @EnvironmentObject private var central: BLECentral
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            ScanView()
                .tabItem { Label("设备", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(0)

            ConfigView(config: central.screenConfig)
                .tabItem { Label("屏设置", systemImage: "slider.horizontal.3") }
                .tag(1)

            LogView(log: central.log)
                .tabItem { Label("日志", systemImage: "text.alignleft") }
                .tag(2)
        }
    }
}
