import SwiftUI

struct ContentView: View {
    @StateObject private var reader = NFCReader()
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(reader.status)
                        .font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    Button {
                        reader.startScan()
                    } label: {
                        Label("Scan Fob", systemImage: "wave.3.right.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!reader.isAvailable)

                    if let r = reader.report {
                        GroupBox("Result") {
                            VStack(alignment: .leading, spacing: 8) {
                                row("Technology", r.technology)
                                row("Family / Type", r.family)
                                row("Identifier", r.identifierHex)
                                row("ID (reversed)", r.identifierReversedHex)
                                if !r.initialSelectedAID.isEmpty { row("AID", r.initialSelectedAID) }
                                if !r.historicalBytesHex.isEmpty { row("Historical Bytes", r.historicalBytesHex) }
                                row("NDEF", r.ndefStatus)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        GroupBox("What this means") {
                            Text(r.verdict)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        GroupBox("Send this to IT / Facilities") {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(r.itSummary)
                                Button {
                                    showShare = true
                                } label: {
                                    Label("Share Full Report", systemImage: "square.and.arrow.up")
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .sheet(isPresented: $showShare) {
                            ShareView(text: r.plainText)
                        }
                    } else {
                        GroupBox("No read? Read this first") {
                            Text("Try 3 times, fob flat on the top-back edge of the phone, case off if it's thick. If you get nothing every time, your fob is almost certainly 125 kHz Prox — the most common office fob in the US. iPhone NFC is 13.56 MHz only, so it cannot read, copy, or emit 125 kHz at all. No app can change that; it's the radio hardware.")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Text("Reader-only by design. This app never stores, transmits, or emulates a credential. It reports only what iOS allows any app to see.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("FobReader")
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.body, design: .monospaced)).textSelection(.enabled)
        }
    }
}

struct ShareView: UIViewControllerRepresentable {
    let text: String
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
