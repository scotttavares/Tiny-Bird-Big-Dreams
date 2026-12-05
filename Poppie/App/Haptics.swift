import UIKit

/// Taps you can feel. Generators are kept warm so the first pop does not lag.
@MainActor
final class Haptics {
    var enabled = true
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let notify = UINotificationFeedbackGenerator()

    func prepare() { light.prepare(); medium.prepare(); rigid.prepare() }

    func play(_ h: Haptic) {
        guard enabled else { return }
        switch h {
        case .tap: light.impactOccurred(intensity: 0.5)
        case .pop: light.impactOccurred()
        case .bullseye: rigid.impactOccurred()
        case .crack: medium.impactOccurred()
        case .bad: notify.notificationOccurred(.error)
        case .big: heavy.impactOccurred()
        case .prize: notify.notificationOccurred(.success)
        }
        light.prepare()
    }
}
