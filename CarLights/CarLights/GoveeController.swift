import Foundation
import CoreBluetooth
import SwiftUI
import UIKit

// MARK: - Govee H6119 wire frames
//
// Byte-exact frames for the Govee H6119, taken from the govee-ble-local
// library (the same library that speaks to the H6098 TV strip):
//   * H6119 device profile: encryption "none" (plaintext, NO handshake or
//     session), colour scheme "h60a6", 6 segments, power form "light".
//   * Frames below were produced by the library's own builders
//     (wire.build.switch / .brightness / .color_rgb_frames) and are
//     reproduced here as layouts; byte 19 is the XOR of bytes 0...18.
// See NOTES.md in this folder for the full record.

enum GoveeFrames {
    static let serviceUUID = CBUUID(string: "00010203-0405-0607-0809-0a0b0c0d1910")
    static let writeCharUUID = CBUUID(string: "00010203-0405-0607-0809-0a0b0c0d2b11")

    /// 20-byte frame: payload in the leading bytes, zero fill, XOR checksum last.
    static func frame(_ payload: [UInt8]) -> Data {
        var bytes = [UInt8](repeating: 0, count: 20)
        for (i, b) in payload.prefix(19).enumerated() { bytes[i] = b }
        var check: UInt8 = 0
        for i in 0..<19 { check ^= bytes[i] }
        bytes[19] = check
        return Data(bytes)
    }

    /// 33 01 01 ... -> on (library: build.switch(true), form "light")
    static func power(on: Bool) -> Data {
        frame([0x33, 0x01, on ? 0x01 : 0x00])
    }

    /// 33 04 <0...100> (library: build.brightness)
    static func brightness(_ percent: Int) -> Data {
        frame([0x33, 0x04, UInt8(max(0, min(100, percent)))])
    }

    /// 33 05 15 01 <R> <G> <B> 00 00 (kelvin) 00 00 00 (tint) 3F (all-6-segments mask)
    /// (library: build.color_rgb_frames, scheme "h60a6", segments = 6)
    static func colour(r: UInt8, g: UInt8, b: UInt8) -> Data {
        frame([0x33, 0x05, 0x15, 0x01, r, g, b, 0, 0, 0, 0, 0, 0x3F])
    }
}

// MARK: - Saved state

struct LightSnapshot {
    let r: UInt8
    let g: UInt8
    let b: UInt8
    let brightness: Int
}

/// Dalton's saved "every start" state, persisted in UserDefaults.
/// The BLE controller reads a snapshot at send time, so the app always
/// dictates the state and the kit's own memory is never relied on.
final class LightSettings: ObservableObject {
    private enum Key {
        static let r = "ignition.r"
        static let g = "ignition.g"
        static let b = "ignition.b"
        static let brightness = "ignition.brightness"
    }

    @Published var red: Double { didSet { save() } }
    @Published var green: Double { didSet { save() } }
    @Published var blue: Double { didSet { save() } }
    @Published var brightness: Double { didSet { save() } }

    init() {
        let d = UserDefaults.standard
        red = d.object(forKey: Key.r) as? Double ?? 255
        green = d.object(forKey: Key.g) as? Double ?? 140
        blue = d.object(forKey: Key.b) as? Double ?? 0
        brightness = d.object(forKey: Key.brightness) as? Double ?? 100
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(red, forKey: Key.r)
        d.set(green, forKey: Key.g)
        d.set(blue, forKey: Key.b)
        d.set(brightness, forKey: Key.brightness)
    }

    var color: Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
    }

    func setColor(_ color: Color) {
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if ui.getRed(&r, green: &g, blue: &b, alpha: &a) {
            red = Double(r * 255)
            green = Double(g * 255)
            blue = Double(b * 255)
        }
    }

    var hexString: String {
        String(format: "#%02X%02X%02X", Int(red), Int(green), Int(blue))
    }

    static func snapshot() -> LightSnapshot {
        let d = UserDefaults.standard
        return LightSnapshot(
            r: UInt8(clamping: Int(d.object(forKey: Key.r) as? Double ?? 255)),
            g: UInt8(clamping: Int(d.object(forKey: Key.g) as? Double ?? 140)),
            b: UInt8(clamping: Int(d.object(forKey: Key.b) as? Double ?? 0)),
            brightness: Int(d.object(forKey: Key.brightness) as? Double ?? 100)
        )
    }
}

// MARK: - BLE controller

enum IgnitionStatus: Equatable {
    case waiting        // watching for the lights (calm, normal)
    case connecting     // lights found, opening the link
    case sending        // writing power / colour / brightness
    case lightsOn       // done — state delivered
    case bluetoothOff   // phone Bluetooth is off
    case unavailable    // Bluetooth not authorised for the app

    var label: String {
        switch self {
        case .waiting: return "Waiting"
        case .connecting: return "Connecting"
        case .sending: return "Sending"
        case .lightsOn: return "Lights on"
        case .bluetoothOff: return "Bluetooth off"
        case .unavailable: return "Bluetooth unavailable"
        }
    }
}

final class GoveeController: NSObject, ObservableObject {
    @Published private(set) var status: IgnitionStatus = .waiting

    private var central: CBCentralManager!
    private var target: CBPeripheral?
    private var writeChar: CBCharacteristic?
    /// Set once the saved state has been delivered on the current connection;
    /// reset on disconnect so the next power-up (next drive) sends again.
    private var sentForConnection = false

    override init() {
        super.init()
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionRestoreIdentifierKey: "com.panhead2016.ignition.central"]
        )
    }

    /// Called on launch and whenever the app returns to the foreground —
    /// the CarPlay Shortcuts automation opens the app, and this is what
    /// makes that opening immediately hunt for the lights.
    func appBecameActive() {
        if status == .lightsOn, target != nil { return }
        startScanningIfPossible()
    }

    /// Manual bench-test: deliver the saved state right now.
    func sendNow() {
        if let target = target, let _ = writeChar, target.state == .connected {
            sentForConnection = false
            deliverSavedState()
        } else {
            startScanningIfPossible()
        }
    }

    private func startScanningIfPossible() {
        guard central.state == .poweredOn else { return }
        guard target == nil else { return }
        status = .waiting
        central.scanForPeripherals(
            withServices: [GoveeFrames.serviceUUID],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
    }

    private func deliverSavedState() {
        guard let target = target, let writeChar = writeChar, !sentForConnection else { return }
        sentForConnection = true
        status = .sending
        let snap = LightSettings.snapshot()
        let frames = [
            GoveeFrames.power(on: true),
            GoveeFrames.colour(r: snap.r, g: snap.g, b: snap.b),
            GoveeFrames.brightness(snap.brightness),
        ]
        // Writes are without-response (the Govee 2b11 characteristic's mode);
        // pace them so the kit's radio never sees a burst.
        for (index, data) in frames.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.2) { [weak self] in
                guard let self = self, target.state == .connected else { return }
                target.writeValue(data, for: writeChar, type: .withoutResponse)
                if index == frames.count - 1 {
                    self.status = .lightsOn
                }
            }
        }
    }
}

extension GoveeController: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            startScanningIfPossible()
        case .poweredOff:
            status = .bluetoothOff
        case .unauthorized:
            status = .unavailable
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager,
                        willRestoreState dict: [String: Any]) {
        // iOS relaunched us for a Bluetooth event: re-adopt any peripheral
        // the system was tracking and keep its delegate wired to us.
        if let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
           let first = peripherals.first {
            first.delegate = self
            target = first
            if first.state == CBPeripheralState.connected {
                first.discoverServices([GoveeFrames.serviceUUID])
            }
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let advertisedName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? peripheral.name ?? ""
        // The H6119 advertises under a Govee name containing its model
        // number (e.g. Govee_H6119_xxxx). iOS exposes no MAC, so the
        // model in the name plus the Govee service UUID is the identity.
        guard advertisedName.localizedCaseInsensitiveContains("H6119") else { return }
        central.stopScan()
        target = peripheral
        peripheral.delegate = self
        status = .connecting
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([GoveeFrames.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        // The kit lost power (car off) or left range: reset and go back
        // to watching, so the next start of the car sends again.
        if peripheral === target {
            target = nil
            writeChar = nil
            sentForConnection = false
            status = .waiting
            startScanningIfPossible()
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        if peripheral === target {
            target = nil
            status = .waiting
            startScanningIfPossible()
        }
    }
}

extension GoveeController: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services where service.uuid == GoveeFrames.serviceUUID {
            peripheral.discoverCharacteristics([GoveeFrames.writeCharUUID], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics where characteristic.uuid == GoveeFrames.writeCharUUID {
            writeChar = characteristic
            deliverSavedState()
        }
    }
}
