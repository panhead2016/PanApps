import Foundation
import Combine

// MARK: - Catalog

struct MachineDef: Identifiable {
    let id: Int
    let name: String
    let baseCost: Double
    let baseRate: Double // coins per second, per machine owned
}

enum GameCatalog {
    static let machines: [MachineDef] = [
        MachineDef(id: 0, name: "Rusty Rookie",    baseCost: 15,            baseRate: 0.2),
        MachineDef(id: 1, name: "Pixel Plunger",   baseCost: 100,           baseRate: 1),
        MachineDef(id: 2, name: "Neon Knights",    baseCost: 1_100,         baseRate: 8),
        MachineDef(id: 3, name: "Dragon's Hoard",  baseCost: 12_000,        baseRate: 47),
        MachineDef(id: 4, name: "Space Cadet '86", baseCost: 130_000,       baseRate: 260),
        MachineDef(id: 5, name: "Haunted Mansion", baseCost: 1_400_000,     baseRate: 1_400),
        MachineDef(id: 6, name: "Turbo Taxi",      baseCost: 20_000_000,    baseRate: 7_800),
        MachineDef(id: 7, name: "Wizard's Tower",  baseCost: 330_000_000,   baseRate: 44_000),
        MachineDef(id: 8, name: "Galaxy Defender", baseCost: 5_100_000_000, baseRate: 260_000),
        MachineDef(id: 9, name: "Chrome Champion", baseCost: 75_000_000_000, baseRate: 1_600_000)
    ]

    /// Cost of each Flipper Power tier (index = tier being bought).
    static let flipperTierCosts: [Double] = [500, 5_000, 50_000, 500_000, 5_000_000, 50_000_000]
    /// Cost of each Machine Tune-Up tier (index = tier being bought).
    static let tuneUpTierCosts: [Double] = [1_000, 10_000, 100_000, 1_000_000, 10_000_000, 100_000_000]

    static let costGrowth = 1.15
    static let offlineRate = 0.5
    static let offlineCapSeconds: TimeInterval = 8 * 60 * 60
}

// MARK: - Number formatting

enum GameNumber {
    /// Below 1000: whole numbers for whole values, one decimal otherwise (e.g. 0.2).
    /// At/above 1000: K / M / B / T / Qa / Qi with up to 3 significant figures.
    static func format(_ value: Double) -> String {
        if value < 1000 {
            if value == value.rounded() {
                return String(format: "%.0f", value)
            }
            return trim(String(format: "%.1f", value))
        }
        let suffixes = ["K", "M", "B", "T", "Qa", "Qi"]
        var scaled = value
        var index = -1
        while scaled >= 1000 && index < suffixes.count - 1 {
            scaled /= 1000
            index += 1
        }
        let raw: String
        if scaled >= 100 {
            raw = String(format: "%.0f", scaled)
        } else if scaled >= 10 {
            raw = String(format: "%.1f", scaled)
        } else {
            raw = String(format: "%.2f", scaled)
        }
        return trim(raw) + suffixes[index]
    }

    private static func trim(_ s: String) -> String {
        guard s.contains(".") else { return s }
        var out = s
        while out.hasSuffix("0") { out.removeLast() }
        if out.hasSuffix(".") { out.removeLast() }
        return out
    }
}

// MARK: - Save data

struct SaveData: Codable {
    var coins: Double = 0
    var machineCounts: [Int] = Array(repeating: 0, count: GameCatalog.machines.count)
    var flipperTier: Int = 0
    var tuneUpTier: Int = 0
    var stars: Int = 0
    var totalEarnedThisRun: Double = 0
    var lifetimeEarned: Double = 0
    var totalTaps: Int = 0
    var rebirths: Int = 0
    var lastSavedAt: Date = Date()
}

struct OfflineReward: Identifiable {
    let id = UUID()
    let amount: Double
    let seconds: TimeInterval
}

// MARK: - Game state / engine

final class GameState: ObservableObject {
    static let saveKey = "pinballTycoonSaveV1"

    @Published var coins: Double = 0
    @Published var machineCounts: [Int] = Array(repeating: 0, count: GameCatalog.machines.count)
    @Published var flipperTier: Int = 0
    @Published var tuneUpTier: Int = 0
    @Published var stars: Int = 0
    @Published var totalEarnedThisRun: Double = 0
    @Published var lifetimeEarned: Double = 0
    @Published var totalTaps: Int = 0
    @Published var rebirths: Int = 0
    @Published var offlineReward: OfflineReward?

    private var lastSavedAt: Date = Date()
    private var tickCount: Int = 0
    private var cancellables = Set<AnyCancellable>()

    init() {
        load()
        grantOfflineEarnings()
        Timer.publish(every: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.tick() }
            .store(in: &cancellables)
    }

    // MARK: Derived values

    /// +10% to everything per banked star.
    var starMultiplier: Double { 1.0 + 0.1 * Double(stars) }

    /// All machine income multiplier from Tune-Up tiers (x2 per tier).
    var tuneUpMultiplier: Double { pow(2.0, Double(tuneUpTier)) }

    var tapValue: Double {
        1.0 * pow(2.0, Double(flipperTier)) * starMultiplier
    }

    var coinsPerSec: Double {
        var base = 0.0
        for (index, def) in GameCatalog.machines.enumerated() {
            base += Double(machineCounts[index]) * def.baseRate
        }
        return base * tuneUpMultiplier * starMultiplier
    }

    func machineCost(_ index: Int) -> Double {
        let def = GameCatalog.machines[index]
        return def.baseCost * pow(GameCatalog.costGrowth, Double(machineCounts[index]))
    }

    /// Total coins/sec one machine type currently produces (all owned copies).
    func machineTotalRate(_ index: Int) -> Double {
        let def = GameCatalog.machines[index]
        return Double(machineCounts[index]) * def.baseRate * tuneUpMultiplier * starMultiplier
    }

    /// Coins/sec a single copy of this machine produces right now.
    func machineUnitRate(_ index: Int) -> Double {
        GameCatalog.machines[index].baseRate * tuneUpMultiplier * starMultiplier
    }

    var starsAvailable: Int {
        Int(floor(sqrt(totalEarnedThisRun / 1_000_000)))
    }

    // MARK: Actions

    func tap() {
        let value = tapValue
        coins += value
        totalEarnedThisRun += value
        lifetimeEarned += value
        totalTaps += 1
    }

    func buyMachine(_ index: Int) {
        let cost = machineCost(index)
        guard coins >= cost else { return }
        coins -= cost
        machineCounts[index] += 1
        save()
    }

    func buyFlipper() {
        guard flipperTier < GameCatalog.flipperTierCosts.count else { return }
        let cost = GameCatalog.flipperTierCosts[flipperTier]
        guard coins >= cost else { return }
        coins -= cost
        flipperTier += 1
        save()
    }

    func buyTuneUp() {
        guard tuneUpTier < GameCatalog.tuneUpTierCosts.count else { return }
        let cost = GameCatalog.tuneUpTierCosts[tuneUpTier]
        guard coins >= cost else { return }
        coins -= cost
        tuneUpTier += 1
        save()
    }

    func rebirth() {
        let gained = starsAvailable
        guard gained > 0 else { return }
        stars += gained
        rebirths += 1
        coins = 0
        machineCounts = Array(repeating: 0, count: GameCatalog.machines.count)
        flipperTier = 0
        tuneUpTier = 0
        totalEarnedThisRun = 0
        save()
    }

    // MARK: Engine

    private func tick() {
        let gain = coinsPerSec * 0.1
        if gain > 0 {
            coins += gain
            totalEarnedThisRun += gain
            lifetimeEarned += gain
        }
        tickCount += 1
        if tickCount % 50 == 0 { // ~every 5 seconds
            save()
        }
    }

    /// Called when the app returns to the foreground.
    func handleForeground() {
        grantOfflineEarnings()
    }

    private func grantOfflineEarnings() {
        let elapsed = Date().timeIntervalSince(lastSavedAt)
        guard elapsed >= 60 else { return }
        let capped = min(elapsed, GameCatalog.offlineCapSeconds)
        let grant = capped * coinsPerSec * GameCatalog.offlineRate
        // Only worth a sheet if it covers at least 60 seconds of earnings.
        guard grant > 0, grant >= coinsPerSec * 60 * GameCatalog.offlineRate else {
            lastSavedAt = Date()
            return
        }
        coins += grant
        totalEarnedThisRun += grant
        lifetimeEarned += grant
        offlineReward = OfflineReward(amount: grant, seconds: capped)
        save()
    }

    // MARK: Persistence

    func save() {
        lastSavedAt = Date()
        let data = SaveData(
            coins: coins,
            machineCounts: machineCounts,
            flipperTier: flipperTier,
            tuneUpTier: tuneUpTier,
            stars: stars,
            totalEarnedThisRun: totalEarnedThisRun,
            lifetimeEarned: lifetimeEarned,
            totalTaps: totalTaps,
            rebirths: rebirths,
            lastSavedAt: lastSavedAt
        )
        if let encoded = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(encoded, forKey: Self.saveKey)
        }
    }

    private func load() {
        guard let raw = UserDefaults.standard.data(forKey: Self.saveKey),
              let data = try? JSONDecoder().decode(SaveData.self, from: raw) else { return }
        coins = data.coins
        if data.machineCounts.count == GameCatalog.machines.count {
            machineCounts = data.machineCounts
        }
        flipperTier = data.flipperTier
        tuneUpTier = data.tuneUpTier
        stars = data.stars
        totalEarnedThisRun = data.totalEarnedThisRun
        lifetimeEarned = data.lifetimeEarned
        totalTaps = data.totalTaps
        rebirths = data.rebirths
        lastSavedAt = data.lastSavedAt
    }
}
