import SpriteKit
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// Rounded lettering for text drawn inside the scene.
enum Ink {
    static func font(_ size: CGFloat, weight: UIFont.Weight = .bold) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if let rounded = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: rounded, size: size)
        }
        return base
    }

    static func fill(_ text: String, size: CGFloat, color: UIColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: font(size),
            .foregroundColor: color,
        ])
    }

    /// Hollow letters, drawn behind the filled ones to give them a rim.
    static func rim(_ text: String, size: CGFloat, color: UIColor = .white, width: CGFloat = 20) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: font(size),
            .foregroundColor: UIColor.clear,
            .strokeColor: color,
            .strokeWidth: NSNumber(value: Double(width)),
        ])
    }
}

/// A line of rimmed text: white outline underneath, colour on top.
final class RimmedLabel: SKNode {
    private let back = SKLabelNode()
    private let front = SKLabelNode()

    override init() {
        super.init()
        for label in [back, front] {
            label.horizontalAlignmentMode = .center
            label.verticalAlignmentMode = .center
            addChild(label)
        }
        back.zPosition = 0
        front.zPosition = 0.01
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func set(_ text: String, size: CGFloat, color: UIColor) {
        back.attributedText = Ink.rim(text, size: size)
        front.attributedText = Ink.fill(text, size: size, color: color)
    }
}

/// Shapes shared by the scene's sparkles, hearts and particles (y points up).
@MainActor
enum Shapes {
    static func heart(_ r: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: -r * 0.45))
        p.addCurve(to: CGPoint(x: 0, y: r * 0.4),
                   control1: CGPoint(x: -r * 1.1, y: r * 0.25),
                   control2: CGPoint(x: -r * 0.75, y: r * 1.05))
        p.addCurve(to: CGPoint(x: 0, y: -r * 0.45),
                   control1: CGPoint(x: r * 0.75, y: r * 1.05),
                   control2: CGPoint(x: r * 1.1, y: r * 0.25))
        p.closeSubpath()
        return p
    }

    static func sparkle(_ r: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: -r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: r), control: .zero)
        p.addQuadCurve(to: CGPoint(x: -r, y: 0), control: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: -r), control: .zero)
        p.closeSubpath()
        return p
    }

    static func heartNode(_ r: CGFloat, fill: UIColor, stroke: UIColor) -> SKShapeNode {
        let node = SKShapeNode(path: heart(r))
        node.fillColor = fill
        node.strokeColor = stroke
        node.lineWidth = 1.6
        return node
    }

    static func sparkleNode(_ r: CGFloat, fill: UIColor) -> SKShapeNode {
        let node = SKShapeNode(path: sparkle(r))
        node.fillColor = fill
        node.strokeColor = .clear
        node.lineWidth = 0
        return node
    }

    static func circleNode(_ r: CGFloat, fill: UIColor) -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: r)
        node.fillColor = fill
        node.strokeColor = .clear
        node.lineWidth = 0
        return node
    }
}

/// One pancake. The top of the stack wears the crown (syrup and strawberry); when a
/// flavour other than buttermilk is on, that flavour peeks out beneath the crown.
final class PancakeNode: SKNode {
    static let pancakeRatio: CGFloat = 241.0 / 420.0
    static let crownRatio: CGFloat = 261.0 / 420.0

    private let body = SKNode()
    private let under = SKSpriteNode()
    private let crown = SKSpriteNode()
    private let badge = RimmedLabel()
    private var badgeKind: SpecialKind?

    override init() {
        super.init()
        addChild(body)
        under.zPosition = 0
        crown.zPosition = 0.1
        crown.isHidden = true
        body.addChild(under)
        body.addChild(crown)
        badge.zPosition = 0.2
        badge.isHidden = true
        addChild(badge)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func apply(width w: CGFloat, isTop: Bool, flavor: SKTexture, crownTexture: SKTexture,
               showPeek: Bool, special: SpecialKind?, squash: CGFloat, flip: CGFloat,
               rotation: CGFloat, flop: CGFloat) {
        let drawW = w * (isTop ? 1.06 : 1.0)
        var drawH = drawW * PancakeNode.pancakeRatio

        if isTop {
            drawH = drawW * PancakeNode.crownRatio
            crown.isHidden = false
            if crown.texture !== crownTexture { crown.texture = crownTexture }
            crown.size = CGSize(width: drawW, height: drawH)
            crown.position = CGPoint(x: 0, y: drawH * 0.12)
            under.isHidden = !showPeek
            if showPeek {
                if under.texture !== flavor { under.texture = flavor }
                under.size = CGSize(width: drawW * 0.99, height: drawW * 0.57)
                under.position = CGPoint(x: 0, y: drawH * 0.12 - 10)
            }
        } else {
            crown.isHidden = true
            under.isHidden = false
            if under.texture !== flavor { under.texture = flavor }
            under.size = CGSize(width: drawW, height: drawH)
            under.position = .zero
        }

        // A floppy pancake reads as a little flatter; a squashed one as wider.
        let bend = max(-1.2, min(1.2, flop))
        let safeSquash = max(0.4, squash)
        body.xScale = (flip < 0 ? -1 : 1) * (1 + (1 - safeSquash) * 0.34)
        body.yScale = safeSquash * (1 - abs(bend) * 0.06)
        body.zRotation = -rotation

        if let kind = special, !isTop {
            if badgeKind != kind {
                badgeKind = kind
                switch kind {
                case .golden:
                    badge.set("✨ +2", size: 13, color: UIColor(hex: 0xD98E04))
                case .honey:
                    badge.set("🍯 STEADY", size: 13, color: UIColor(hex: 0xB5630A))
                }
            }
            badge.isHidden = false
            badge.position = CGPoint(x: 0, y: drawH * 0.25)
        } else {
            badge.isHidden = true
        }
    }
}
