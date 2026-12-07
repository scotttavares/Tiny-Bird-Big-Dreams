import GameKit
import UIKit

/// Game Center: world leaderboards for the score modes and an achievement for every badge.
/// The game never needs it. Everything here does nothing until the player is signed in.
@MainActor
final class GameCenter: NSObject, ObservableObject, GKGameCenterControllerDelegate {
    @Published private(set) var signedIn = false
    /// Called each time Game Center says whether the player is signed in.
    var onChange: (Bool) -> Void = { _ in }

    private var started = false
    /// Apple's sign-in screen, kept until the player asks for something that needs it.
    private var signIn: UIViewController?

    /// The leaderboard for a mode, as set up in App Store Connect. Nil for modes with no board.
    static func board(_ mode: ModeID) -> String? {
        GameData.boardModes.contains(mode) ? "poppie.board.\(mode.rawValue)" : nil
    }
    static func achievement(_ badge: String) -> String { "poppie.badge.\(badge)" }

    func start() {
        guard !started else { return }
        started = true
        GKLocalPlayer.local.authenticateHandler = { @Sendable [weak self] controller, _ in
            DispatchQueue.main.async { self?.authChanged(controller) }
        }
    }

    private func authChanged(_ controller: UIViewController?) {
        signIn = controller
        let now = GKLocalPlayer.local.isAuthenticated
        if now != signedIn { signedIn = now }
        onChange(now)
    }

    func submit(_ score: Int, mode: ModeID) {
        guard signedIn, score > 0, let id = GameCenter.board(mode) else { return }
        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [id]) { _ in }
    }

    /// Marks badges as earned. `banner` shows Apple's "achievement earned" banner, for one won just now.
    func earn(_ badges: [String], banner: Bool) {
        guard signedIn, !badges.isEmpty else { return }
        let list = badges.map { id -> GKAchievement in
            let a = GKAchievement(identifier: GameCenter.achievement(id))
            a.percentComplete = 100
            a.showsCompletionBanner = banner
            return a
        }
        GKAchievement.report(list) { _ in }
    }

    /// Opens the world leaderboard for a mode. Returns false if the player is not signed in and cannot be asked to.
    @discardableResult
    func showBoard(_ mode: ModeID) -> Bool {
        guard let id = GameCenter.board(mode) else { return false }
        return show { GKGameCenterViewController(leaderboardID: id, playerScope: .global, timeScope: .allTime) }
    }

    @discardableResult
    func showAchievements() -> Bool {
        show { GKGameCenterViewController(state: .achievements) }
    }

    private func show(_ make: () -> GKGameCenterViewController) -> Bool {
        if !signedIn {
            guard let controller = signIn else { return false }
            present(controller)
            return true
        }
        let controller = make()
        controller.gameCenterDelegate = self
        present(controller)
        return true
    }

    private func present(_ controller: UIViewController) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let shown = top.presentedViewController, !shown.isBeingDismissed { top = shown }
        guard top !== controller, controller.presentingViewController == nil else { return }
        top.present(controller, animated: true)
    }

    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        DispatchQueue.main.async { gameCenterViewController.dismiss(animated: true) }
    }
}
