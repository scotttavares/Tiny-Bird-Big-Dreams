import SwiftUI

@main
struct PoppieApp: App {
    @StateObject private var model = GameModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .onAppear {
                    model.startLoop()
                    if model.shot == nil { model.gameCenter.start() } // no sign-in banner over the scripted screenshots
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        model.startLoop()
                    } else {
                        // Leaving the app mid-round pauses it rather than letting the clock run out unseen.
                        if model.state == .playing || model.state == .countdown, !model.paused { model.togglePause() }
                        model.save()
                        model.stopLoop()
                    }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        ZStack {
            LinearGradient(colors: model.theme.bg.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            if model.splash {
                SplashView().transition(.opacity)
            } else {
                GameScreen().transition(.opacity)
            }
            if let toast = model.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(rounded(15, .bold))
                        .foregroundStyle(Color(hex: "#fde68a"))
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Capsule().fill(Color(hex: "#0b0f19").opacity(0.94)))
                        .overlay(Capsule().stroke(Color(hex: "#facc15"), lineWidth: 1.5))
                        .padding(.bottom, 28)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.splash)
        .animation(.spring(duration: 0.3), value: model.toast)
        .tint(model.accent)
    }
}

/// Poppie drawn live, wherever a face is wanted.
struct MascotView: View {
    var mood: Mood
    var outfit: String
    var hex: String
    var still = false

    var body: some View {
        TimelineView(.animation(paused: still)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                Mascot.draw(ctx, x: size.width / 2, y: size.height * 0.62, R: size.width * 0.26, t: t, mood: mood, outfit: outfit, hex: hex, still: still)
            }
        }
        .accessibilityHidden(true)
    }
}

struct SplashView: View {
    @EnvironmentObject var model: GameModel
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            MascotView(mood: .happy, outfit: model.profile.equipped(.outfit), hex: model.theme.accent)
                .frame(width: 220, height: 220)
            Text("POPPIE")
                .font(rounded(64, .heavy))
                .foregroundStyle(LinearGradient(colors: [model.accent, Color(hex: "#f472b6")], startPoint: .leading, endPoint: .trailing))
            Text("Pop fast. Stay sharp. Catch the Fever.")
                .font(rounded(17, .semibold))
                .foregroundStyle(Color(hex: "#cbd5e1"))
            Spacer()
            Text("Tap to play")
                .font(rounded(20, .bold))
                .foregroundStyle(.white)
                .opacity(pulse ? 1 : 0.45)
            Text("A TINY BIRD, BIG DREAMS GAME")
                .font(rounded(11, .semibold))
                .foregroundStyle(Color(hex: "#64748b"))
                .padding(.bottom, 24)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { model.dismissSplash() }
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Poppie. Tap to play.")
    }
}
