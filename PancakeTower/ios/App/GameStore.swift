import SwiftUI
import SpriteKit

enum GamePhase: Equatable {
    /// The title screen is up; the kitchen shows a little starter stack behind it.
    case splash
    case playing
    case paused
    /// The stack is falling over; the result card follows.
    case toppling
    case over
}

struct GameResult: Equatable {
    let pancakes: Int
    let earned: Int
    let best: Int
    let message: String
}

/// What the screens show and what is kept between launches. The scene does the stacking
/// and writes its progress here.
@MainActor
final class GameStore: ObservableObject {
    static let saveKey = "pancake_tower_save_v1"

    @Published var save: SaveData {
        didSet {
            if save != oldValue { persist() }
        }
    }

    @Published var phase: GamePhase = .splash
    @Published var mode: GameMode = .story
    @Published var customerIdx = 0
    /// Pancakes placed on top of the starter one.
    @Published var placed = 0
    @Published var combo = 1
    @Published var level = 1
    @Published var rushTimeLeft = Rules.rushSeconds
    @Published var result: GameResult?

    /// Counters the screens watch to play a little bounce.
    @Published var starPulse = 0
    @Published var comboPop = 0
    @Published var cheer = 0

    private let defaults: UserDefaults

    lazy var scene: PancakeScene = {
        let scene = PancakeScene(size: CGSize(width: 390, height: 844))
        scene.scaleMode = .resizeFill
        scene.store = self
        return scene
    }()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: GameStore.saveKey),
           let decoded = try? JSONDecoder().decode(SaveData.self, from: data) {
            var loaded = decoded
            if !loaded.unlockedFlavors.contains("classic") { loaded.unlockedFlavors.insert("classic", at: 0) }
            if !loaded.unlockedFlavors.contains(loaded.activeFlavor) { loaded.activeFlavor = "classic" }
            save = loaded
        } else {
            save = SaveData()
        }
        Sound.shared.muted = save.muted
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(save) {
            defaults.set(data, forKey: GameStore.saveKey)
        }
    }

    var order: Order {
        Rules.order(at: customerIdx)
    }

    func toggleMute() {
        save.muted.toggle()
        Sound.shared.muted = save.muted
        if save.muted {
            Sound.shared.stopMusic()
        } else {
            Sound.shared.click()
            Sound.shared.startMusic()
        }
    }

    func setPlayerName(_ raw: String) {
        let cleaned = Board.cleanName(raw)
        if cleaned != save.playerName { save.playerName = cleaned }
    }
}
