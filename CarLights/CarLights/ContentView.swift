import SwiftUI

// Ignition — dark, cast-iron-and-amber. One screen: a live footwell-glow
// preview of the saved state, the colour and brightness that produce it,
// and the status of the link to the lights.

private enum Palette {
    static let background = Color(red: 0.055, green: 0.051, blue: 0.043)
    static let surface = Color(red: 0.098, green: 0.090, blue: 0.078)
    static let surfaceEdge = Color.white.opacity(0.07)
    static let amber = Color(red: 1.0, green: 0.659, blue: 0.149)
    static let textPrimary = Color(red: 0.96, green: 0.94, blue: 0.90)
    static let textSecondary = Color(red: 0.62, green: 0.59, blue: 0.54)
}

private struct Swatch: Identifiable {
    let id = UUID()
    let name: String
    let r: Double
    let g: Double
    let b: Double
}

private let swatches: [Swatch] = [
    Swatch(name: "Amber", r: 255, g: 140, b: 0),
    Swatch(name: "Gold", r: 255, g: 190, b: 0),
    Swatch(name: "Sunset", r: 255, g: 94, b: 0),
    Swatch(name: "Crimson", r: 230, g: 0, b: 35),
    Swatch(name: "Rose", r: 255, g: 45, b: 120),
    Swatch(name: "Ice", r: 120, g: 200, b: 255),
    Swatch(name: "Azure", r: 0, g: 110, b: 255),
    Swatch(name: "Mint", r: 0, g: 255, b: 170),
    Swatch(name: "Warm white", r: 255, g: 180, b: 90),
    Swatch(name: "White", r: 255, g: 255, b: 255),
]

struct ContentView: View {
    @EnvironmentObject private var settings: LightSettings
    @EnvironmentObject private var controller: GoveeController
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    GlowPreview()
                    summaryCard
                    colourSection
                    brightnessSection
                    sendButton
                    NavigationLink {
                        SetupView()
                    } label: {
                        HStack {
                            Image(systemName: "gearshape")
                            Text("Setup & Shortcuts")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                        }
                        .foregroundColor(Palette.textPrimary)
                        .padding(16)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.surfaceEdge, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("")
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(Palette.amber)
        .onAppear { controller.appBecameActive() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { controller.appBecameActive() }
        }
    }

    // MARK: pieces

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("IGNITION")
                    .font(.system(size: 15, weight: .bold))
                    .tracking(3.5)
                    .foregroundColor(Palette.amber)
                Text("Govee car lights · H6119")
                    .font(.footnote)
                    .foregroundColor(Palette.textSecondary)
            }
            Spacer()
            statusPill
        }
    }

    private var statusPill: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(statusDotColour)
                .frame(width: 8, height: 8)
            Text(controller.status.label)
                .font(.footnote.weight(.medium))
                .foregroundColor(Palette.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Palette.surface, in: Capsule())
        .overlay(Capsule().stroke(Palette.surfaceEdge, lineWidth: 1))
    }

    private var statusDotColour: Color {
        switch controller.status {
        case .lightsOn: return settings.color
        case .connecting, .sending: return Palette.amber
        case .waiting: return Palette.textSecondary
        case .bluetoothOff, .unavailable: return Palette.textSecondary.opacity(0.5)
        }
    }

    private var summaryCard: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(settings.color)
                .frame(width: 22, height: 22)
                .shadow(color: settings.color.opacity(0.8), radius: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text("Every start")
                    .font(.caption.weight(.semibold))
                    .tracking(1.2)
                    .foregroundColor(Palette.textSecondary)
                Text("\(settings.hexString) at \(Int(settings.brightness))%")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Palette.textPrimary)
            }
            Spacer()
            Image(systemName: "car.fill")
                .foregroundColor(Palette.textSecondary)
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.surfaceEdge, lineWidth: 1))
    }

    private var colourSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("COLOUR")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5), spacing: 14) {
                ForEach(swatches) { swatch in
                    let colour = Color(red: swatch.r / 255, green: swatch.g / 255, blue: swatch.b / 255)
                    let selected = Int(settings.red) == Int(swatch.r)
                        && Int(settings.green) == Int(swatch.g)
                        && Int(settings.blue) == Int(swatch.b)
                    Button {
                        settings.red = swatch.r
                        settings.green = swatch.g
                        settings.blue = swatch.b
                    } label: {
                        Circle()
                            .fill(colour)
                            .frame(height: 46)
                            .shadow(color: colour.opacity(0.55), radius: selected ? 10 : 4)
                            .overlay(
                                Circle().stroke(selected ? Palette.amber : Color.clear, lineWidth: 2.5)
                                    .padding(-4)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(swatch.name)
                }
            }
            ColorPicker("Custom colour", selection: colourBinding, supportsOpacity: false)
                .foregroundColor(Palette.textPrimary)
                .padding(.top, 2)
        }
    }

    private var colourBinding: Binding<Color> {
        Binding(
            get: { settings.color },
            set: { settings.setColor($0) }
        )
    }

    private var brightnessSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionLabel("BRIGHTNESS")
                Spacer()
                Text("\(Int(settings.brightness))%")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(Palette.textPrimary)
            }
            Slider(value: $settings.brightness, in: 1...100, step: 1)
                .tint(Palette.amber)
        }
    }

    private var sendButton: some View {
        Button {
            controller.sendNow()
        } label: {
            Text("Send now")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color(red: 0.10, green: 0.08, blue: 0.03))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Palette.amber, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .tracking(1.6)
            .foregroundColor(Palette.textSecondary)
    }
}

// MARK: - Footwell glow preview

/// A stylised cabin: dark dash line up top, two footwell pools of light
/// at the bottom that mirror the saved colour and brightness live.
private struct GlowPreview: View {
    @EnvironmentObject private var settings: LightSettings

    var body: some View {
        let glow = settings.color
        let strength = 0.25 + 0.75 * (settings.brightness / 100)
        ZStack {
            RoundedRectangle(cornerRadius: 28)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.13, green: 0.115, blue: 0.095),
                                 Color(red: 0.05, green: 0.045, blue: 0.038)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
            // dashboard band
            VStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 5)
                    .padding(.horizontal, 34)
                    .padding(.top, 26)
                Spacer()
            }
            // footwell pools
            HStack {
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [glow.opacity(0.95 * strength), glow.opacity(0.35 * strength), glow.opacity(0)],
                            center: .center, startRadius: 4, endRadius: 95
                        )
                    )
                    .frame(width: 190, height: 120)
                    .blur(radius: 6)
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [glow.opacity(0.95 * strength), glow.opacity(0.35 * strength), glow.opacity(0)],
                            center: .center, startRadius: 4, endRadius: 95
                        )
                    )
                    .frame(width: 190, height: 120)
                    .blur(radius: 6)
            }
            .padding(.top, 56)
            // centre console glow
            Ellipse()
                .fill(glow.opacity(0.35 * strength))
                .frame(width: 90, height: 46)
                .blur(radius: 16)
                .padding(.top, 84)
        }
        .frame(height: 215)
        .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.surfaceEdge, lineWidth: 1))
        .animation(.easeInOut(duration: 0.25), value: settings.hexString)
        .animation(.easeInOut(duration: 0.25), value: settings.brightness)
    }
}

// MARK: - Setup

struct SetupView: View {
    @EnvironmentObject private var controller: GoveeController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Make it automatic")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Palette.textPrimary)
                Text("Ignition sends your saved colour and brightness the moment it sees the lights. One Shortcuts automation makes that happen on its own every drive:")
                    .foregroundColor(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 12) {
                    step(1, "Open the Shortcuts app and tap Automation.")
                    step(2, "Tap + and choose CarPlay, then Connects.")
                    step(3, "Set it to Run Immediately — no confirmation.")
                    step(4, "Add the action Open App and choose Ignition.")
                }
                .padding(18)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.surfaceEdge, lineWidth: 1))
                Text("Plug in, CarPlay connects, Ignition opens and the lights come up the way you left them — every time. If the phone is locked, a Face ID glance lets the launch through.")
                    .foregroundColor(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Two habits keep it reliable: don't force-quit Ignition (iOS can't wake a force-quit app), and leave Bluetooth on. Ignition also watches in the background as a second net for the days the shortcut doesn't fire.")
                    .foregroundColor(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    controller.sendNow()
                } label: {
                    Text("Send now — bench test")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(red: 0.10, green: 0.08, blue: 0.03))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Palette.amber, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                Text("Status: \(controller.status.label)")
                    .font(.footnote)
                    .foregroundColor(Palette.textSecondary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("Setup")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.footnote.weight(.bold))
                .foregroundColor(Color(red: 0.10, green: 0.08, blue: 0.03))
                .frame(width: 22, height: 22)
                .background(Palette.amber, in: Circle())
            Text(text)
                .foregroundColor(Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
