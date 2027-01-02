import SwiftUI
import SpriteKit

@main
struct PancakeTowerApp: App {
    @StateObject private var store = GameStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}

/// The pop-up that is open over the kitchen, if any.
enum Overlay: Equatable {
    case pause
    case shop
    case map
    case story(Int)
    case board
    case modes
}

struct ContentView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var overlay: Overlay?
    /// True when the open pop-up paused a running game and should start it again on closing.
    @State private var resumeOnClose = false
    @State private var showSplash = true

    var body: some View {
        GeometryReader { geo in
            ZStack {
                SpriteView(scene: store.scene, preferredFramesPerSecond: 120)
                    .ignoresSafeArea()

                hud

                overlayView

                if let result = store.result, store.phase == .over {
                    GameOverCard(result: result, onRetry: retry)
                }

                if showSplash {
                    SplashView(onPlay: startFromSplash)
                        .transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear {
                applyInsets(top: geo.safeAreaInsets.top, bottom: geo.safeAreaInsets.bottom)
            }
            .onChange(of: geo.safeAreaInsets.top) { _, newTop in
                applyInsets(top: newTop, bottom: geo.safeAreaInsets.bottom)
            }
            .onChange(of: geo.safeAreaInsets.bottom) { _, newBottom in
                applyInsets(top: geo.safeAreaInsets.top, bottom: newBottom)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Sound.shared.resume()
            } else if store.phase == .playing {
                // Leaving the app mid-game pauses it.
                store.phase = .paused
                resumeOnClose = false
                overlay = .pause
            }
        }
        .onChange(of: store.phase) { _, newPhase in
            Sound.shared.musicPaused = (newPhase == .paused)
        }
    }

    private func applyInsets(top: CGFloat, bottom: CGFloat) {
        store.scene.topInset = top
        store.scene.bottomInset = bottom
    }

    // MARK: Heads-up display

    private var hud: some View {
        VStack(spacing: 0) {
            TopBar(onPause: pause)
            ZStack(alignment: .top) {
                LevelBadges()
                    .padding(.top, 9)
                HStack(alignment: .top) {
                    CustomerCard()
                    Spacer()
                    PowerUpPills(onUseHoney: { store.scene.useHoney() })
                }
                .padding(.horizontal, 10)
                .padding(.top, 22)
            }
            Spacer(minLength: 0)
            BottomBar(
                onDrop: { store.scene.drop() },
                onShop: { open(.shop) },
                onMap: { open(.map) },
                onBoard: { open(.board) },
                onMute: { store.toggleMute() })
        }
    }

    // MARK: Pop-ups

    @ViewBuilder
    private var overlayView: some View {
        if let overlay = overlay {
            switch overlay {
            case .pause:
                PauseCard(onResume: resume, onModes: showModes, onRestart: restart)
            case .shop:
                ShopCard(onClose: close)
            case .map:
                MapCard(onOpen: { idx in self.overlay = .story(idx) }, onClose: close)
            case .story(let idx):
                StoryCard(index: idx,
                          onPlay: { cook(idx) },
                          onBack: {
                              Sound.shared.click()
                              self.overlay = .map
                          })
            case .board:
                BoardCard(onClose: close)
            case .modes:
                ModesCard(onPlay: playChosenMode)
            }
        }
    }

    // MARK: Actions

    private func startFromSplash() {
        Sound.shared.levelUp()
        Sound.shared.startMusic()
        withAnimation(.easeOut(duration: 0.42)) {
            showSplash = false
        }
        store.phase = .playing
    }

    /// Opens a pop-up from a running game, pausing it meanwhile.
    private func open(_ target: Overlay) {
        guard store.phase == .playing, overlay == nil else { return }
        Sound.shared.click()
        resumeOnClose = true
        store.phase = .paused
        overlay = target
    }

    private func close() {
        Sound.shared.click()
        overlay = nil
        if resumeOnClose && store.phase == .paused {
            store.phase = .playing
        }
        resumeOnClose = false
    }

    private func pause() {
        guard store.phase == .playing, overlay == nil else { return }
        Sound.shared.click()
        resumeOnClose = false
        store.phase = .paused
        overlay = .pause
    }

    private func resume() {
        Sound.shared.click()
        overlay = nil
        store.phase = .playing
    }

    private func showModes() {
        Sound.shared.click()
        overlay = .modes
    }

    private func restart() {
        Sound.shared.click()
        startFresh()
    }

    private func playChosenMode() {
        Sound.shared.click()
        startFresh()
    }

    private func retry() {
        Sound.shared.click()
        startFresh()
    }

    /// Starts the chosen story chapter.
    private func cook(_ index: Int) {
        Sound.shared.click()
        store.mode = .story
        store.customerIdx = index
        startFresh()
    }

    private func startFresh() {
        overlay = nil
        resumeOnClose = false
        store.scene.resetGame()
        store.phase = .playing
    }
}
