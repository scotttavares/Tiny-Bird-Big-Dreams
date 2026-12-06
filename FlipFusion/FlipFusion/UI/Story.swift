import AVFoundation
import SwiftUI

/// The story of the game, told as a short film before a new player's first stage:
/// the Fusion Core kept eleven worlds turning, it cracked, and a spark named Flip
/// fell out to put it back together. Three scenes, each a few seconds of film
/// ("story-1.mp4" and so on) over the painting it was made from.
enum Story {
    static let key = "ff.storySeen"

    static let pages: [(art: String, title: String, words: String)] = [
        ("story-1", "The Fusion Core", "At the heart of eleven worlds floated the Fusion Core. Its light kept every world turning in harmony."),
        ("story-2", "The night it cracked", "One night the Core broke apart. Its pieces scattered across the worlds, and the worlds began to spin out of control."),
        ("story-3", "A spark named Flip", "One small spark fell out with them. Merge the pieces, calm each world's guardian, and help Flip make the Core whole again."),
    ]

    /// The ending, shown when the last guardian is calmed.
    static let ending: [(art: String, title: String, words: String)] = [
        ("ending-1", "The Core is whole", "Every guardian is calm and every world turns in harmony again. You did it. Flip is home."),
        ("ending-1", "A second orbit", "The worlds keep turning, and their guardians will want a rematch. Travel them again: this time they are tougher."),
    ]

    /// Where a scene's film is in the app, if it is there.
    static func film(_ art: String) -> URL? {
        Bundle.main.url(forResource: art, withExtension: "mp4")
    }
}

/// A film filling its frame, with no controls.
struct MovieLayer: UIViewRepresentable {
    let player: AVPlayer

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
    }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .clear
        view.playerLayer?.videoGravity = .resizeAspectFill
        view.playerLayer?.player = player
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.playerLayer?.player = player
    }
}

/// The opening story. Each scene plays by itself and leads into the next; the last
/// one stops on its final picture and waits. "Next" hurries a scene along, and
/// "Skip" or the last scene's button ends the story.
struct StoryIntro: View {
    /// The scenes to tell: the opening unless told otherwise.
    var pages = Story.pages
    /// The words on the last scene's button.
    var lastLabel = "Let's go!"
    let onDone: () -> Void

    @State private var page = 0
    @State private var player = AVPlayer()
    /// True once the scene's words have come up.
    @State private var wordsIn = false
    @AppStorage(SoundPlayer.enabledKey) private var soundOn = true

    var body: some View {
        let last = pages.count - 1
        let shown = pages[min(page, last)]

        ZStack {
            Color(hex: 0x070A26)
                .ignoresSafeArea()

            // The scene's painting, with its film playing over it. The painting is
            // the film's first picture, so the film starts without a jump.
            GeometryReader { geo in
                ZStack {
                    Group {
                        if ObstacleArt.has(shown.art) {
                            Image(shown.art)
                                .resizable()
                                .scaledToFill()
                        } else {
                            LinearGradient(colors: [Color(hex: 0x2A1B6B), Color(hex: 0x070A26)], startPoint: .top, endPoint: .bottom)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .id(page)
                    .transition(.opacity)

                    if Story.film(shown.art) != nil {
                        MovieLayer(player: player)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .id(page)
                            .transition(.opacity)
                    }
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Skip") {
                        finish()
                    }
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .accessibilityLabel(Text("Skip the story"))
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)

                Spacer()

                VStack(spacing: 10) {
                    Text(shown.title)
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: Theme.fusion, startPoint: .leading, endPoint: .trailing))
                        .multilineTextAlignment(.center)
                    Text(shown.words)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        ForEach(0...last, id: \.self) { index in
                            Capsule()
                                .fill(index == page ? Theme.counter : Color.white.opacity(0.3))
                                .frame(width: index == page ? 22 : 8, height: 6)
                        }
                    }
                    .padding(.top, 2)

                    Button {
                        if page >= last {
                            finish()
                        } else {
                            show(page + 1)
                        }
                    } label: {
                        Text(page >= last ? lastLabel : "Next")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: 240)
                            .frame(height: 54)
                            .background(Capsule().fill(LinearGradient(colors: Theme.flip.reversed(), startPoint: .top, endPoint: .bottom)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 2))
                    }
                    .buttonStyle(BounceButtonStyle())
                    .padding(.top, 6)
                }
                .opacity(wordsIn ? 1 : 0)
                .offset(y: wordsIn ? 0 : 14)
                .padding(.horizontal, 26)
                .padding(.top, 60)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(colors: [Color(hex: 0x070A26, opacity: 0), Color(hex: 0x070A26, opacity: 0.92)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4))
                        .ignoresSafeArea()
                )
            }
        }
        // Nothing under the story is to be touched while it is up.
        .contentShape(Rectangle())
        .onAppear {
            show(0)
        }
        .onDisappear {
            player.pause()
        }
        // A scene that has played to its end leads into the next; the last one waits.
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { _ in
            if page < last {
                show(page + 1)
            }
        }
    }

    /// Starts a scene: its film from the beginning, and its words a moment later.
    private func show(_ scene: Int) {
        wordsIn = false
        withAnimation(.easeInOut(duration: 0.5)) {
            page = scene
        }
        if let film = Story.film(pages[min(scene, pages.count - 1)].art) {
            player.replaceCurrentItem(with: AVPlayerItem(url: film))
            player.isMuted = !soundOn
            player.play()
        } else {
            player.replaceCurrentItem(with: nil)
        }
        withAnimation(.easeOut(duration: 0.6).delay(0.5)) {
            wordsIn = true
        }
    }

    private func finish() {
        player.pause()
        onDone()
    }
}

/// A world's guardian saying its piece as its boss stage starts: its picture, its
/// name and a line. A tap sends it away.
struct GuardianBubble: View {
    let critter: Critter
    let words: String
    let onTap: () -> Void

    var body: some View {
        let card = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: onTap) {
            HStack(spacing: 12) {
                CritterSprite(critter: critter, width: 72)
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("BOSS  ·  " + critter.title.uppercased())
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(Color(hex: 0xFF8AA5))
                    Text(words)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Tap the coins up top for help in this fight")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.label)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: 350)
            .background(card.fill(Color(hex: 0x070A26, opacity: 0.96)))
            .overlay(card.strokeBorder(Color(hex: 0xD9345B), lineWidth: 2))
            .shadow(color: Color.black.opacity(0.5), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }
}

/// Flip popping up at the corner of the board with a word of cheer.
struct FlipCheer: View {
    let words: String
    let side: CGFloat

    @State private var isIn = false

    /// What Flip says after an ordinary good move, and after a chain or a big merge.
    static let kind = ["Good job!", "Nice one!", "You've got this!", "Keep it up!", "Lovely merge!", "Way to go!", "Brilliant!"]
    static let wild = ["What a chain!", "Wow!", "Amazing!", "You're on fire!", "Superb!"]

    var body: some View {
        HStack(alignment: .bottom, spacing: -6) {
            Group {
                if ObstacleArt.has("hero-flip") {
                    Image("hero-flip")
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "star.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color(hex: 0xFFD54A))
                }
            }
            .frame(width: side * 0.25, height: side * 0.25)
            .rotationEffect(.degrees(isIn ? -6 : 12))
            .shadow(color: Color(hex: 0xFFE26A, opacity: 0.8), radius: 8)

            Text(words)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x2A1B6B))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Capsule().fill(Color.white))
                .overlay(Capsule().strokeBorder(Color(hex: 0xFFD54A), lineWidth: 2))
                .shadow(color: Color.black.opacity(0.35), radius: 4, y: 2)
                .offset(y: -side * 0.13)
        }
        .scaleEffect(isIn ? 1 : 0.2, anchor: .bottomLeading)
        .opacity(isIn ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
                isIn = true
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Flip says: " + words))
    }
}
