import Foundation
import CoreNFC

struct FobReport: Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var technology: String = "—"
    var family: String = "—"
    var identifierHex: String = "—"          // UID / IDm, reversed + as-read
    var identifierReversedHex: String = "—"
    var sakAtqa: String = ""
    var initialSelectedAID: String = ""
    var historicalBytesHex: String = ""
    var applicationPropertyHex: String = ""
    var iso15693Manufacturer: String = ""
    var iso15693Serial: String = ""
    var felicaSystemCodes: String = ""
    var ndefStatus: String = "Not checked"
    var ndefCapacity: String = ""
    var ndefMessage: String = ""
    var verdict: String = ""
    var itSummary: String = ""

    var plainText: String {
        """
        FobReader Report — \(date.formatted(date: .abbreviated, time: .standard))
        Technology: \(technology)
        Family / Type: \(family)
        Identifier (as read): \(identifierHex)
        Identifier (reversed): \(identifierReversedHex)
        \(sakAtqa.isEmpty ? "" : "SAK / ATQA: \(sakAtqa)\n")\
        \(initialSelectedAID.isEmpty ? "" : "Initial Selected AID: \(initialSelectedAID)\n")\
        \(historicalBytesHex.isEmpty ? "" : "Historical Bytes: \(historicalBytesHex)\n")\
        \(applicationPropertyHex.isEmpty ? "" : "Application Property: \(applicationPropertyHex)\n")\
        \(iso15693Manufacturer.isEmpty ? "" : "ISO15693 Manufacturer Code: \(iso15693Manufacturer)\n")\
        \(iso15693Serial.isEmpty ? "" : "ISO15693 Serial: \(iso15693Serial)\n")\
        \(felicaSystemCodes.isEmpty ? "" : "FeliCa System Codes: \(felicaSystemCodes)\n")\
        NDEF Status: \(ndefStatus)
        \(ndefCapacity.isEmpty ? "" : "NDEF Capacity: \(ndefCapacity)\n")\
        \(ndefMessage.isEmpty ? "" : "NDEF Message: \(ndefMessage)\n")
        Verdict: \(verdict)

        What to ask IT/Facilities:
        \(itSummary)
        """
    }
}

final class NFCReader: NSObject, ObservableObject {
    @Published var report: FobReport?
    @Published var status: String = "Tap Scan, then hold the fob flat against the top-back of the iPhone."
    @Published var scanCount: Int = 0

    private var session: NFCTagReaderSession?

    var isAvailable: Bool { NFCTagReaderSession.readingAvailable }

    func startScan() {
        guard NFCTagReaderSession.readingAvailable else {
            status = "NFC tag reading is not available on this device."
            return
        }
        session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693, .iso18092], delegate: self, queue: nil)
        session?.alertMessage = "Hold your work fob flat against the top-back of the iPhone."
        session?.begin()
        status = "Scanning… hold the fob still for 2–3 seconds."
    }

    private func finish(_ report: FobReport, alert: String) {
        DispatchQueue.main.async {
            self.report = report
            self.scanCount += 1
            self.status = alert
        }
        session?.alertMessage = alert
        session?.invalidate()
    }

    private func verdict(for report: FobReport) -> (String, String) {
        let fam = report.family.lowercased()
        let tech = report.technology.lowercased()
        if fam.contains("desfire") {
            return ("MIFARE DESFire (13.56 MHz, secure). This is an encrypted credential — the secret never leaves the fob, so it cannot be copied to iPhone/Apple Watch by any app. It CAN usually be issued as a proper mobile/Wallet credential by the access-control vendor.",
                    "Our fob reads as MIFARE DESFire. Do we support DESFire mobile credentials / Employee Badge in Apple Wallet (e.g. HID Seos/Mobile Access, Lenel, Genetec, Brivo) on our door readers? If so, please provision one for my iPhone/Watch.")
        }
        if tech.contains("iso 7816") || tech.contains("iso7816") || fam.contains("7816") {
            return ("ISO 7816 smart credential (13.56 MHz, secure — HID iCLASS SE / Seos class). Encrypted challenge-response; not copyable by an app. This class is exactly what HID Mobile Access / Apple Wallet Employee Badge is built for, if your readers + head-end are licensed for it.",
                    "Our fob reads as an ISO 7816 secure credential (iCLASS SE / Seos class). Do we support HID Mobile Access or Employee Badge in Apple Wallet on our readers? If so, please provision a mobile credential for me.")
        }
        if fam.contains("ultralight") {
            return ("MIFARE Ultralight (13.56 MHz, low-security). Unusual for a door fob — may be a secondary tag. Still cannot be emulated by an iPhone app (iOS has no card-emulation API for apps).",
                    "Our fob reads as MIFARE Ultralight. Is that the door credential, or a secondary tag? Do we have a mobile credential option?")
        }
        if fam.contains("plus") {
            return ("MIFARE Plus (13.56 MHz, secure). Encrypted; not copyable by an app. Ask IT about the vendor's mobile credential for this system.",
                    "Our fob reads as MIFARE Plus. Do we support a mobile / Apple Wallet credential for this system? If so, please provision one for me.")
        }
        if tech.contains("15693") {
            return ("ISO 15693 (13.56 MHz — HID iCLASS legacy class uses this family in some deployments). Legacy iCLASS can sometimes be cloned to a physical card by specialist hardware, but an iPhone/Apple Watch still cannot emulate it — iOS gives apps no card-emulation path.",
                    "Our fob reads as ISO 15693. What access platform are our readers on, and do we support a mobile credential for it?")
        }
        if tech.contains("felica") {
            return ("FeliCa (13.56 MHz). Not a typical US workplace door credential — may be a transit/secondary chip in the fob.",
                    "Our fob reads as FeliCa. Is that the door credential, or a secondary chip?")
        }
        return ("13.56 MHz tag detected, family not fully identified by iOS. iOS deliberately cannot read protected sectors / secret keys, so this report shows everything an app is allowed to see. Share it with IT — they can match it to the reader platform.",
                "Attached is the full iOS NFC read of my fob. Can you identify the credential platform from this and tell me if a mobile / Apple Wallet version is available?")
    }

    private func hex(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
    private func hexReversed(_ data: Data) -> String {
        data.reversed().map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

extension NFCReader: NFCTagReaderSessionDelegate {
    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        DispatchQueue.main.async {
            if let nfcError = error as? NFCReaderError, nfcError.code == .readerSessionInvalidationErrorFirstNDEFTagRead {
                return
            }
            // User-cancel is normal; don't overwrite a good report with an error.
            if self.report == nil {
                self.status = "Scan ended. If nothing was detected after 2–3 tries, the fob is very likely 125 kHz Prox — a different radio the iPhone physically cannot read or emit. That also rules out phone/Watch emulation."
            }
        }
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        if tags.count > 1 {
            session.alertMessage = "More than one tag — hold only the fob to the phone."
            session.restartPolling()
            return
        }
        session.connect(to: tag) { [weak self] error in
            guard let self else { return }
            if let error {
                session.alertMessage = "Couldn't connect: \(error.localizedDescription)"
                session.restartPolling()
                return
            }
            var r = FobReport()
            switch tag {
            case .miFare(let t):
                r.technology = "ISO 14443-A / MIFARE"
                r.identifierHex = self.hex(t.identifier)
                r.identifierReversedHex = self.hexReversed(t.identifier)
                switch t.mifareFamily {
                case .ultralight: r.family = "MIFARE Ultralight"
                case .plus: r.family = "MIFARE Plus"
                case .desfire: r.family = "MIFARE DESFire"
                case .unknown: r.family = "MIFARE (family not exposed by iOS — Classic presents this way; iOS cannot read Classic protected sectors)"
                @unknown default: r.family = "MIFARE (unknown)"
                }
            case .iso7816(let t):
                r.technology = "ISO 7816 (secure smart credential)"
                r.family = "ISO 7816 — iCLASS SE / Seos class"
                r.identifierHex = self.hex(t.identifier)
                r.identifierReversedHex = self.hexReversed(t.identifier)
                r.initialSelectedAID = t.initialSelectedAID
                r.historicalBytesHex = self.hex(t.historicalBytes ?? Data())
                r.applicationPropertyHex = self.hex(t.applicationProperty)
            case .iso15693(let t):
                r.technology = "ISO 15693"
                r.family = "ISO 15693 tag"
                r.identifierHex = self.hex(t.identifier)
                r.identifierReversedHex = self.hexReversed(t.identifier)
                r.iso15693Manufacturer = String(t.icManufacturerCode)
                r.iso15693Serial = self.hex(t.icSerialNumber)
            case .feliCa(let t):
                r.technology = "FeliCa"
                r.family = "FeliCa"
                r.identifierHex = self.hex(t.currentIDm)
                r.identifierReversedHex = self.hexReversed(t.currentIDm)
                r.felicaSystemCodes = t.currentSystemCode.map { self.hex($0) }.joined(separator: ", ")
            @unknown default:
                r.technology = "Unknown tag type"
                r.family = "Unknown"
            }

            // NDEF check (most door fobs are NOT NDEF — "not NDEF" is expected and informative)
            if case .miFare(let mifareTag) = tag {
                mifareTag.queryNDEFStatus { status, capacity, _ in
                    switch status {
                    case .notSupported: r.ndefStatus = "Not NDEF (expected for a door fob)"
                    case .readOnly: r.ndefStatus = "NDEF, read-only"; r.ndefCapacity = "\(capacity) bytes"
                    case .readWrite: r.ndefStatus = "NDEF, read/write"; r.ndefCapacity = "\(capacity) bytes"
                    @unknown default: r.ndefStatus = "Unknown"
                    }
                    let v = self.verdict(for: r); r.verdict = v.0; r.itSummary = v.1
                    self.finish(r, alert: "Fob identified: \(r.family)")
                }
            } else {
                r.ndefStatus = "Not checked for this technology (door fobs are normally not NDEF)"
                let v = self.verdict(for: r); r.verdict = v.0; r.itSummary = v.1
                self.finish(r, alert: "Fob identified: \(r.family)")
            }
        }
    }
}
