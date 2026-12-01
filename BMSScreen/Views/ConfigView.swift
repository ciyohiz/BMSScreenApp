import SwiftUI
import Combine

struct ConfigView: View {
    @EnvironmentObject private var central: BLECentral
    @ObservedObject var config: ScreenConfig

    @State private var now = Date()
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("连接状态")) {
                    HStack {
                        Text(central.isConnected ? "已连接 \(central.connectedName)" : "未连接，先去「设备」页连上")
                            .font(.footnote)
                            .foregroundColor(central.isConnected ? .primary : .secondary)
                        Spacer()
                        Button("读取") {
                            config.readAll()
                        }
                        .font(.footnote)
                    }
                }

                Section(header: Text("显示开关"),
                        footer: Text("都是 1 字节写入，改完立即生效并存到屏幕 flash（0x3F000），重启后保持。")) {
                    ForEach(ScreenSwitch.all) { item in
                        Toggle(isOn: Binding(
                            get: { config.values[item.id] ?? false },
                            set: { config.set(item.id, on: $0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                Text(String(format: "0x%04X", item.id) + (item.detail.isEmpty ? "" : " · " + item.detail))
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }

                Section(header: Text("页面与时间"),
                        footer: Text(pageFooter)) {
                    Picker("屏幕页面", selection: Binding(
                        get: { config.page },
                        set: { config.setPage($0) }
                    )) {
                        Text("电池仪表盘").tag(ScreenConfigProfile.dashboardPage)
                        Text("时钟页面").tag(ScreenConfigProfile.clockPage)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .disabled(!central.isConnected || !config.pageSupported)

                    HStack {
                        Text("手机时间")
                        Spacer()
                        Text(Self.clockFormatter.string(from: now))
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    }

                    HStack {
                        Button(config.timeSyncInFlight ? "校时中…" : "同步时间") {
                            config.syncTime()
                        }
                        .disabled(!central.isConnected || !config.timeSupported || config.timeSyncInFlight)
                        Spacer()
                        Text(config.screenTimeText)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }

                Section(header: Text("只读诊断")) {
                    HStack {
                        Text("FE06 设置记录")
                            .font(.footnote)
                        Spacer()
                        Text(config.recordHex.isEmpty ? "—" : config.recordHex)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("FE07 OTA 诊断")
                            .font(.footnote)
                        Spacer()
                        Text(config.otaDiagHex.isEmpty ? "—" : config.otaDiagHex)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }

                if !config.lastResult.isEmpty {
                    Section {
                        Text(config.lastResult)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }

                Section(header: Text("协议参考"),
                        footer: Text("SUOTA 服务 FEF5。App 按特征 UUID 全局查找，服务改了也不影响。")) {
                    ForEach(protocolItems) { item in
                        HStack {
                            Text(item.name)
                                .font(.caption)
                            Spacer()
                            Text(item.uuid)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .listStyle(GroupedListStyle())
            .navigationTitle("屏设置")
            .onAppear {
                if central.isConnected && !config.synced {
                    config.readAll()
                }
            }
            .onReceive(ticker) { now = $0 }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var pageFooter: String {
        if central.isConnected && !config.pageSupported {
            return "当前屏幕固件不支持切页，请先升级到 V1.18 及以上。"
        }
        if central.isConnected && !config.timeSupported {
            return "当前屏幕固件不支持校时，请先升级到 V1.18 及以上。"
        }
        return "切页会存到屏幕 flash，重启后保持。屏幕本身没有 RTC，每次连接 App 会自动按手机时间校时；时间不保存，断电后需重新连一次。"
    }

    private var protocolItems: [ProtocolItem] {
        let profile = SUOTAProfile()
        return [
            ProtocolItem(name: "MEM_DEV", uuid: profile.memDevUUID.uuidString),
            ProtocolItem(name: "GPIO_MAP", uuid: profile.gpioMapUUID.uuidString),
            ProtocolItem(name: "PATCH_LEN", uuid: profile.patchLenUUID.uuidString),
            ProtocolItem(name: "PATCH_DATA", uuid: profile.patchDataUUID.uuidString),
            ProtocolItem(name: "STATUS", uuid: profile.statusUUID.uuidString),
            ProtocolItem(name: "FE0A 页面", uuid: "0000FE0A-0000-1000-8000-00805F9B34FB"),
            ProtocolItem(name: "FE0B 校时", uuid: "0000FE0B-0000-1000-8000-00805F9B34FB")
        ]
    }
}

struct LogView: View {
    @ObservedObject var log: EventLog

    var body: some View {
        NavigationView {
            List(log.items) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text(EventLog.timeString(item.time))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .frame(width: 62, alignment: .leading)
                    Text(item.text)
                        .font(.system(size: 12, design: .monospaced))
                }
            }
            .listStyle(PlainListStyle())
            .navigationTitle("日志")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("清空") {
                        log.clear()
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
