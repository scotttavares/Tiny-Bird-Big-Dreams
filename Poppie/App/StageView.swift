import SwiftUI
import UIKit

/// The play field: a live canvas with a layer on top that catches every finger separately.
struct StageView: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let scale = model.stageScale
                let painter = Painter(engine: model.engine, fx: model.fx, W: model.engine.width, H: model.engine.height, t: t,
                                      themeID: model.themeID, skin: model.profile.equipped(.skin), accent: model.accent)
                Canvas { ctx, _ in
                    var c = ctx
                    c.scaleBy(x: scale, y: scale)
                    painter.draw(c)
                }
            }
            .overlay(TouchCatcher { model.touch($0) })
            .onAppear { model.setStage(geo.size) }
            .onChange(of: geo.size) { _, size in model.setStage(size) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1.5))
        .accessibilityLabel("Stage")
        .accessibilityHint("Tap the orbs before their rings run out")
    }
}

/// SwiftUI gestures follow one finger at a time. Two thumbs tapping fast need every touch counted.
struct TouchCatcher: UIViewRepresentable {
    var onTouch: (CGPoint) -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.isMultipleTouchEnabled = true
        v.backgroundColor = .clear
        v.onTouch = onTouch
        return v
    }

    func updateUIView(_ view: TouchView, context: Context) { view.onTouch = onTouch }

    final class TouchView: UIView {
        var onTouch: ((CGPoint) -> Void)?
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { onTouch?(t.location(in: self)) }
        }
    }
}
