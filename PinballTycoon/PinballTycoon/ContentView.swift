import SwiftUI

// MARK: - 8-bit theme

enum Theme {
    static let navy = Color(red: 0.04, green: 0.05, blue: 0.14)
    static let panel = Color(red: 0.09, green: 0.11, blue: 0.24)
    static let panelEdge = Color(red: 0.02, green: 0.02, blue: 0.06)
    static let cyan = Color(red: 0.15, green: 0.90, blue: 1.00)
    static let magenta = Color(red: 1.00, green: 0.25, blue: 0.80)
    static let yellow = Color(red: 1.00, green: 0.85, blue: 0.20)
    static let green = Color(red: 0.35, green: 0.95, blue: 0.40)
    static let dimText = Color(red: 0.65, green: 0.70, blue: 0.85)
}

func mono(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
    Font.system(size: size, weight: weight, design: .monospaced)
}

/// Chunky square panel: flat fill, thick border, hard offset shadow. No rounded corners.
struct PixelPanel<Content: View>: View {
    var fill: Color = Theme.panel
    var edge: Color = Theme.panelEdge
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(
                ZStack {
                    Rectangle().fill(Color.black).offset(x: 5, y: 5)
                    Rectangle().fill(fill)
                    Rectangle().strokeBorder(edge, lineWidth: 3)
                }
            )
    }
}

/// Chunky square button with a hard offset shadow that "presses" down.
struct PixelButton: View {
    let title: String
    var fill: Color = Theme.cyan
    var textColor: Color = Color(red: 0.02, green: 0.05, blue: 0.10)
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(mono(14))
                .foregroundColor(enabled ? textColor : Theme.dimText)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    ZStack {
                        Rectangle().fill(Color.black).offset(x: 4, y: 4)
                        Rectangle().fill(enabled ? fill : Theme.panel)
                        Rectangle().strokeBorder(Theme.panelEdge, lineWidth: 3)
                    }
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

// MARK: - Root

struct ContentView: View {
    @EnvironmentObject var game: GameState

    var body: some View {
        TabView {
            ArcadeView()
                .tabItem {
                    Label("ARCADE", systemImage: "gamecontroller.fill")
                }
            UpgradesView()
                .tabItem {
                    Label("UPGRADES", systemImage: "arrow.up.square.fill")
                }
            RebirthView()
                .tabItem {
                    Label("REBIRTH", systemImage: "sparkles")
                }
        }
        .tint(Theme.cyan)
        .preferredColorScheme(.dark)
        .sheet(item: $game.offlineReward) { reward in
            OfflineRewardView(reward: reward)
        }
    }
}

/// Shared balance header shown at the top of every tab.
struct BalanceHeader: View {
    @EnvironmentObject var game: GameState

    var body: some View {
        PixelPanel {
            VStack(spacing: 4) {
                Text("\(GameNumber.format(game.coins)) COINS")
                    .font(mono(24, .black))
                    .foregroundColor(Theme.yellow)
                HStack(spacing: 16) {
                    Text("\(GameNumber.format(game.coinsPerSec))/SEC")
                        .font(mono(13))
                        .foregroundColor(Theme.cyan)
                    Text("TAP +\(GameNumber.format(game.tapValue))")
                        .font(mono(13))
                        .foregroundColor(Theme.green)
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                        Text("\(game.stars)")
                    }
                    .font(mono(13))
                    .foregroundColor(Theme.magenta)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
        }
    }
}

// MARK: - Arcade tab

private struct FloatText: Identifiable {
    let id = UUID()
    let text: String
    let xOffset: CGFloat
}

struct ArcadeView: View {
    @EnvironmentObject var game: GameState
    @State private var heroScale: CGFloat = 1.0
    @State private var floats: [FloatText] = []
    @State private var tapTrigger = 0

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    BalanceHeader()

                    // Hero tap machine
                    ZStack {
                        PixelArtView(design: PixelArt.hero)
                            .frame(width: 210)
                            .scaleEffect(heroScale)
                        ForEach(floats) { item in
                            Text(item.text)
                                .font(mono(20, .black))
                                .foregroundColor(Theme.yellow)
                                .shadow(color: .black, radius: 0, x: 2, y: 2)
                                .offset(x: item.xOffset, y: -110)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .padding(.top, 26)
                    .contentShape(Rectangle())
                    .onTapGesture { doTap() }
                    .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)

                    Text("TAP THE MACHINE!")
                        .font(mono(13))
                        .foregroundColor(Theme.dimText)

                    // Machine shop
                    VStack(alignment: .leading, spacing: 10) {
                        Text("MACHINE SHOP")
                            .font(mono(18, .black))
                            .foregroundColor(Theme.cyan)
                        ForEach(GameCatalog.machines) { def in
                            MachineRow(index: def.id)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(14)
            }
        }
    }

    private func doTap() {
        game.tap()
        tapTrigger += 1
        withAnimation(.spring(response: 0.12, dampingFraction: 0.45)) {
            heroScale = 0.93
        }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.55).delay(0.08)) {
            heroScale = 1.0
        }
        let item = FloatText(
            text: "+\(GameNumber.format(game.tapValue))",
            xOffset: CGFloat.random(in: -70...70)
        )
        withAnimation(.easeOut(duration: 0.25)) {
            floats.append(item)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            withAnimation(.easeIn(duration: 0.2)) {
                floats.removeAll { $0.id == item.id }
            }
        }
    }
}

struct MachineRow: View {
    @EnvironmentObject var game: GameState
    let index: Int

    var body: some View {
        let def = GameCatalog.machines[index]
        let owned = game.machineCounts[index]
        let cost = game.machineCost(index)
        let affordable = game.coins >= cost

        PixelPanel {
            HStack(spacing: 12) {
                PixelArtView(design: PixelArt.machines[index])
                    .frame(width: 52)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(def.name.uppercased())
                            .font(mono(14, .black))
                            .foregroundColor(.white)
                        Text("x\(owned)")
                            .font(mono(13))
                            .foregroundColor(Theme.yellow)
                    }
                    Text("\(GameNumber.format(game.machineUnitRate(index)))/SEC EACH")
                        .font(mono(11))
                        .foregroundColor(Theme.dimText)
                    if owned > 0 {
                        Text("TOTAL \(GameNumber.format(game.machineTotalRate(index)))/SEC")
                            .font(mono(11))
                            .foregroundColor(Theme.cyan)
                    }
                }
                Spacer()
                PixelButton(
                    title: "\(GameNumber.format(cost))",
                    fill: Theme.green,
                    enabled: affordable
                ) {
                    game.buyMachine(index)
                }
            }
            .padding(10)
        }
    }
}

// MARK: - Upgrades tab

struct UpgradesView: View {
    @EnvironmentObject var game: GameState

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    BalanceHeader()

                    UpgradeRow(
                        title: "FLIPPER POWER",
                        detail: "Tap value x2 per tier. Now: +\(GameNumber.format(game.tapValue)) per tap.",
                        tier: game.flipperTier,
                        costs: GameCatalog.flipperTierCosts,
                        action: { game.buyFlipper() }
                    )

                    UpgradeRow(
                        title: "MACHINE TUNE-UP",
                        detail: "ALL machine income x2 per tier. Now: x\(GameNumber.format(game.tuneUpMultiplier)).",
                        tier: game.tuneUpTier,
                        costs: GameCatalog.tuneUpTierCosts,
                        action: { game.buyTuneUp() }
                    )

                    Text("UPGRADES RESET ON REBIRTH. STARS DO NOT.")
                        .font(mono(11))
                        .foregroundColor(Theme.dimText)
                        .multilineTextAlignment(.center)
                }
                .padding(14)
            }
        }
    }
}

struct UpgradeRow: View {
    @EnvironmentObject var game: GameState
    let title: String
    let detail: String
    let tier: Int
    let costs: [Double]
    let action: () -> Void

    var body: some View {
        let maxed = tier >= costs.count
        let cost = maxed ? 0 : costs[tier]
        PixelPanel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title)
                        .font(mono(16, .black))
                        .foregroundColor(.white)
                    Spacer()
                    Text("TIER \(tier)/\(costs.count)")
                        .font(mono(13))
                        .foregroundColor(Theme.yellow)
                }
                // Tier pips
                HStack(spacing: 5) {
                    ForEach(0..<costs.count, id: \.self) { i in
                        Rectangle()
                            .fill(i < tier ? Theme.magenta : Theme.panelEdge)
                            .frame(width: 22, height: 12)
                            .overlay(Rectangle().strokeBorder(Color.black, lineWidth: 2))
                    }
                }
                Text(detail)
                    .font(mono(12))
                    .foregroundColor(Theme.dimText)
                HStack {
                    Spacer()
                    if maxed {
                        Text("MAXED OUT")
                            .font(mono(14, .black))
                            .foregroundColor(Theme.magenta)
                    } else {
                        PixelButton(
                            title: "BUY \(GameNumber.format(cost))",
                            fill: Theme.green,
                            enabled: game.coins >= cost,
                            action: action
                        )
                    }
                }
            }
            .padding(12)
        }
    }
}

// MARK: - Rebirth tab

struct RebirthView: View {
    @EnvironmentObject var game: GameState
    @State private var showConfirm = false

    /// Pre-computed so the stat lines in the body stay trivial for the
    /// type-checker (the inline arithmetic versions timed it out).
    private var currentBonusPercent: Int {
        Int((game.starMultiplier - 1) * 100)
    }

    private var bonusAfterRebirthPercent: Int {
        let totalStars = game.stars + game.starsAvailable
        let multiplier = 1 + 0.1 * Double(totalStars)
        return Int((multiplier - 1) * 100)
    }

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    BalanceHeader()

                    PixelPanel(fill: Theme.panel) {
                        VStack(spacing: 10) {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                Text("REBIRTH")
                            }
                            .font(mono(22, .black))
                            .foregroundColor(Theme.magenta)

                            Text("Tear the arcade down and start over. You lose your coins, machines and upgrades — but every Star you bank pays out forever: each one gives +10% to ALL income and tap value.")
                                .font(mono(12))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)

                            statLine("STARS BANKED", "\(game.stars)")
                            statLine("READY TO BANK", "\(game.starsAvailable)")
                            statLine("CURRENT BONUS", "+\(currentBonusPercent)%")
                            statLine("BONUS AFTER REBIRTH", "+\(bonusAfterRebirthPercent)%")

                            PixelButton(
                                title: "REBIRTH FOR \(game.starsAvailable) STARS",
                                fill: Theme.magenta,
                                textColor: .white,
                                enabled: game.starsAvailable > 0
                            ) {
                                showConfirm = true
                            }
                            .padding(.top, 4)

                            Text("EARN 1,000,000 COINS IN ONE RUN TO BANK YOUR FIRST STAR. EACH NEXT ONE NEEDS QUADRATICALLY MORE.")
                                .font(mono(10))
                                .foregroundColor(Theme.dimText)
                                .multilineTextAlignment(.center)
                        }
                        .padding(14)
                    }

                    PixelPanel {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("HALL OF FAME")
                                .font(mono(16, .black))
                                .foregroundColor(Theme.cyan)
                            statLine("TOTAL TAPS", "\(game.totalTaps)")
                            statLine("LIFETIME COINS", GameNumber.format(game.lifetimeEarned))
                            statLine("COINS THIS RUN", GameNumber.format(game.totalEarnedThisRun))
                            statLine("REBIRTHS", "\(game.rebirths)")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                    }
                }
                .padding(14)
            }
        }
        .alert("REBIRTH THE ARCADE?", isPresented: $showConfirm) {
            Button("CANCEL", role: .cancel) { }
            Button("REBIRTH", role: .destructive) {
                game.rebirth()
            }
        } message: {
            Text("This resets your coins, machines and upgrades to zero. You bank \(game.starsAvailable) Stars, for a permanent +\(game.starsAvailable * 10)% bonus.")
        }
    }

    private func statLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(mono(12))
                .foregroundColor(Theme.dimText)
            Spacer()
            Text(value)
                .font(mono(13))
                .foregroundColor(Theme.yellow)
        }
    }
}

// MARK: - Offline earnings sheet

struct OfflineRewardView: View {
    @EnvironmentObject var game: GameState
    let reward: OfflineReward

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
            VStack(spacing: 18) {
                PixelArtView(design: PixelArt.hero)
                    .frame(width: 130)
                Text("WHILE YOU WERE GONE")
                    .font(mono(20, .black))
                    .foregroundColor(Theme.cyan)
                    .multilineTextAlignment(.center)
                Text("Your machines kept earning at half speed for \(durationText).")
                    .font(mono(13))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text("+\(GameNumber.format(reward.amount)) COINS")
                    .font(mono(24, .black))
                    .foregroundColor(Theme.yellow)
                PixelButton(title: "COLLECT", fill: Theme.green) {
                    game.offlineReward = nil
                }
            }
            .padding(24)
        }
        .presentationDetents([.medium])
    }

    private var durationText: String {
        let hours = Int(reward.seconds) / 3600
        let minutes = (Int(reward.seconds) % 3600) / 60
        if hours > 0 {
            return "\(hours)H \(minutes)M"
        }
        return "\(minutes)M"
    }
}
