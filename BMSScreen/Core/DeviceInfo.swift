import Foundation
import Combine
import CoreBluetooth

/// 读取设备标准 DIS 服务（0x180A）里的版本与身份信息。
/// 固件把 BMS_FW_VERSION 同时写进 0x2A26（固件版本）和 0x2A28（软件版本），
/// 所以连接后能直接在设备页看到屏幕当前跑的版本。
final class DeviceInfo: ObservableObject {

    @Published private(set) var firmwareVersion = "—"
    @Published private(set) var softwareVersion = "—"
    @Published private(set) var modelNumber = "—"
    @Published private(set) var hardwareVersion = "—"
    @Published private(set) var manufacturer = "—"
    @Published private(set) var serialNumber = "—"

    private enum Field {
        case firmware
        case software
        case model
        case hardware
        case manufacturer
        case serial
    }

    func reset() {
        firmwareVersion = "—"
        softwareVersion = "—"
        modelNumber = "—"
        hardwareVersion = "—"
        manufacturer = "—"
        serialNumber = "—"
    }

    func readAll(using central: BLECentral) {
        guard central.isConnected else {
            reset()
            return
        }

        firmwareVersion = "读取中…"
        softwareVersion = "读取中…"
        modelNumber = "读取中…"
        hardwareVersion = "读取中…"
        manufacturer = "读取中…"
        serialNumber = "读取中…"

        read(central, uuid: "2A26", field: .firmware)
        read(central, uuid: "2A28", field: .software)
        read(central, uuid: "2A24", field: .model)
        read(central, uuid: "2A27", field: .hardware, fallback: "DA14585")
        read(central, uuid: "2A29", field: .manufacturer)
        read(central, uuid: "2A25", field: .serial)
    }

    private func read(_ central: BLECentral, uuid: String, field: Field, fallback: String = "不支持") {
        let id = CBUUID(string: uuid)
        guard let characteristic = central.characteristic(id) else {
            set(field, fallback)
            return
        }

        central.observe(id) { [weak self] data in
            guard let self = self else { return }
            let text = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self.set(field, text.isEmpty ? "—" : text)
        }
        central.peripheral?.readValue(for: characteristic)
    }

    private func set(_ field: Field, _ value: String) {
        switch field {
        case .firmware:
            firmwareVersion = value
        case .software:
            softwareVersion = value
        case .model:
            modelNumber = value
        case .hardware:
            hardwareVersion = value
        case .manufacturer:
            manufacturer = value
        case .serial:
            serialNumber = value
        }
    }
}
