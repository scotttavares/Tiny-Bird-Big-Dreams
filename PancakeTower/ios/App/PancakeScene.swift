import SpriteKit
import UIKit

/// The kitchen: spatula, plate, the wobbling stack and everything that flies off it.
///
/// The game's numbers are written per 1/60 s. Each frame works out `f`, the number of
/// 1/60 s steps that passed, so play is the same speed on 60 Hz and 120 Hz screens.
/// Positions are kept with y pointing down from the top of the screen and turned the
/// right way up only when nodes are placed (`pt`).
final class PancakeScene: SKScene {
    weak var store: GameStore?
    /// Safe-area insets, set by the screen that hosts the scene.
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 0

    // MARK: State

    private struct Layer {
        var offsetX: CGFloat
        /// Height of the pancake's middle above the plate surface.
        var lift: CGFloat
        var w: CGFloat
        var squash: CGFloat
        var flop: CGFloat
        var flopVel: CGFloat
        var special: SpecialKind?
        var flip: CGFloat
        var baseTilt: CGFloat
        let node: PancakeNode
    }

    private struct Held {
        var w: CGFloat
        var special: SpecialKind?
        var flip: CGFloat
        var baseTilt: CGFloat
    }

    private struct Falling {
        var x: CGFloat
        var y: CGFloat
        var vy: CGFloat
        var rot: CGFloat
        var vrot: CGFloat
        var held: Held
        var missed: Bool
        /// How far off the top pancake's middle the drop was aimed, measured at the tap.
        var aimDx: CGFloat
    }

    /// The pancake hangs a little left of the spatula's handle; drops start where it is drawn.
    private static let heldOffsetX: CGFloat = -16

    private struct Piece {
        var layer: Layer
        var isTop: Bool
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var rot: CGFloat
        var vrot: CGFloat
    }

    private enum ParticleKind {
        case star, heart, puff
    }

    private struct Particle {
        let node: SKNode
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var life: CGFloat
        let maxLife: CGFloat
    }

    private var stack: [Layer] = []
    private var held: Held?
    private var falling: Falling?
    private var pieces: [Piece] = []
    private var particles: [Particle] = []

    private var combo = 1
    private var level = 1
    private var earnedThisRun = 0
    private var dropsMade = 0
    private var rushLeft = Rules.rushSeconds
    private var rushClock: CGFloat = 0

    private var cameraY: CGFloat = 0
    private var wobblePhase: CGFloat = 0
    private var wobbleAmp: CGFloat = 0
    private var comOffset: CGFloat = 0
    private var stackTilt: CGFloat = 0
    private var dangerLevel: CGFloat = 0
    private var toppleTimer: CGFloat = 0
    private var toppleMessage = ""
    private var finalHeight: Int?

    private var spatulaX: CGFloat = 0
    private var spatulaDir: CGFloat = -1
    private var spatulaSpeed: CGFloat = 2.2
    private var spatulaFlick: CGFloat = 0
    private var spatulaCooldown: CGFloat = 0

    private var plateHappy: CGFloat = 0
    private var custCheerTimer: CGFloat = 0
    private var custPopIn: CGFloat = 0

    private var lastTime: TimeInterval = 0
    private var clock: TimeInterval = 0

    // MARK: Nodes

    private var built = false
    private var textures: [String: SKTexture] = [:]
    private let bgNode = SKSpriteNode()
    private let decorLayer = SKNode()
    private var decorSignature = ""
    private var ambientHearts: [SKShapeNode] = []
    private var ambientSparkles: [SKShapeNode] = []
    private var lightGlows: [SKShapeNode] = []
    private var balloons: [SKNode] = []
    private var shimmer: [SKShapeNode] = []
    private let customerNode = SKSpriteNode()
    private var customerHeart = SKShapeNode()
    private var plateShadow = SKShapeNode()
    private let plateNode = SKSpriteNode()
    private let meter = SKNode()
    private var meterBar = SKShapeNode()
    private var meterDot = SKShapeNode()
    private let meterLabel = RimmedLabel()
    private var guideRing = SKShapeNode()
    private let heldNode = PancakeNode()
    private let fallingNode = PancakeNode()
    private let spatulaNode = SKSpriteNode()

    private let heartSpots: [(x: CGFloat, y: CGFloat, r: CGFloat, color: UInt32, phase: CGFloat)] = [
        (0.14, 0.43, 10, 0xFFB8D2, 0.3),
        (0.85, 0.41, 11, 0xD2C0FF, 2.1),
        (0.22, 0.31, 7, 0xFFD9E8, 4.0),
        (0.78, 0.29, 8, 0xFFF0B8, 1.2),
    ]
    private let sparkleSpots: [(x: CGFloat, y: CGFloat)] = [(0.18, 0.36), (0.81, 0.35), (0.72, 0.25), (0.3, 0.26)]
    private let balloonSpots: [(x: CGFloat, y: CGFloat, color: UInt32, phase: CGFloat)] = [
        (0.09, 0.34, 0xFF9EBB, 0.2),
        (0.91, 0.32, 0x8ECBFF, 1.8),
        (0.14, 0.45, 0xFFE07D, 3.1),
    ]

    // MARK: Geometry

    private var vw: CGFloat { size.width }
    private var vh: CGFloat { size.height }

    /// Turns a top-down position into the scene's bottom-up one.
    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: size.height - y)
    }

    private func plateSurfaceY() -> CGFloat {
        vh * 0.755
    }

    private func spatulaScreenY() -> CGFloat {
        vh * 0.315
    }

    private func layerY(_ index: Int) -> CGFloat {
        plateSurfaceY() - stack[index].lift
    }

    /// Where a layer is drawn: its own offset, the sway, and the lean of the whole stack.
    private func stackScreenX(_ index: Int) -> CGFloat {
        let hFrac = CGFloat(index) / CGFloat(max(1, stack.count))
        let curve = hFrac * hFrac
        let sway = sin(wobblePhase) * wobbleAmp * (0.35 * hFrac + 0.65 * curve)
        let leanShift = sin(stackTilt) * (CGFloat(index) * Rules.layerStep)
        return vw / 2 + stack[index].offsetX + sway + leanShift * 0.48
    }

    private func currentStability() -> Stability {
        Rules.stability(offsets: stack.map { $0.offsetX }, widths: stack.map { $0.w })
    }

    /// Turns a per-1/60 s easing share into the share for `f` such steps.
    private func ease(_ k: CGFloat, _ f: CGFloat) -> CGFloat {
        1 - pow(1 - k, f)
    }

    private func texture(_ name: String) -> SKTexture {
        if let cached = textures[name] { return cached }
        let made = SKTexture(imageNamed: name)
        textures[name] = made
        return made
    }

    // MARK: Setup

    override func didMove(to view: SKView) {
        if view.bounds.width > 0 && view.bounds.height > 0 {
            size = view.bounds.size
        }
        if !built {
            built = true
            build()
            bootShowcase()
        }
        layoutStatic()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        if built { layoutStatic() }
    }

    private func build() {
        backgroundColor = UIColor(hex: 0xFFF6DF)

        bgNode.texture = texture("bg_kitchen")
        bgNode.zPosition = -10
        addChild(bgNode)

        for spot in heartSpots {
            let heart = Shapes.heartNode(spot.r, fill: UIColor(hex: spot.color), stroke: UIColor(hex: 0xE3A4BC))
            heart.zPosition = -6
            addChild(heart)
            ambientHearts.append(heart)
        }
        for _ in sparkleSpots {
            let sparkle = Shapes.sparkleNode(7, fill: UIColor(white: 1, alpha: 0.85))
            sparkle.zPosition = -4
            addChild(sparkle)
            ambientSparkles.append(sparkle)
        }

        decorLayer.zPosition = -5
        addChild(decorLayer)

        customerNode.zPosition = 1
        addChild(customerNode)
        customerHeart = Shapes.heartNode(8, fill: UIColor(hex: 0xFF99BB), stroke: UIColor(hex: 0xD9487A))
        customerHeart.zPosition = 1.5
        customerHeart.isHidden = true
        addChild(customerHeart)

        plateShadow = SKShapeNode(ellipseOf: CGSize(width: 100, height: 30))
        plateShadow.fillColor = UIColor(red: 139 / 255, green: 98 / 255, blue: 72 / 255, alpha: 0.13)
        plateShadow.strokeColor = .clear
        plateShadow.lineWidth = 0
        plateShadow.zPosition = 2
        addChild(plateShadow)

        plateNode.texture = texture("plate")
        plateNode.zPosition = 3
        addChild(plateNode)

        // Balance meter: a bar, a centre notch and a dot that slides with the lean.
        meter.zPosition = 2000
        meter.isHidden = true
        meterBar = SKShapeNode(rect: CGRect(x: -64, y: -6, width: 128, height: 12), cornerRadius: 6)
        meterBar.fillColor = UIColor(red: 1, green: 253 / 255, blue: 245 / 255, alpha: 0.88)
        meterBar.strokeColor = UIColor(hex: 0xE5CFC0)
        meterBar.lineWidth = 2.5
        meter.addChild(meterBar)
        let notch = SKShapeNode(rect: CGRect(x: -1, y: -5, width: 2, height: 10))
        notch.fillColor = UIColor(hex: 0xB89B89)
        notch.strokeColor = .clear
        notch.lineWidth = 0
        notch.zPosition = 0.1
        meter.addChild(notch)
        meterDot = SKShapeNode(circleOfRadius: 7.5)
        meterDot.fillColor = UIColor(hex: 0x5BD3A6)
        meterDot.strokeColor = .white
        meterDot.lineWidth = 2
        meterDot.zPosition = 0.2
        meter.addChild(meterDot)
        meterLabel.set("WOBBLY! Balance it!", size: 12, color: UIColor(hex: 0xE04D7D))
        meterLabel.position = CGPoint(x: 0, y: 20)
        meterLabel.zPosition = 0.3
        meterLabel.isHidden = true
        meter.addChild(meterLabel)
        addChild(meter)

        // Dashed ring showing where the next pancake should land.
        let ringPath = CGPath(ellipseIn: CGRect(x: -36, y: -9, width: 72, height: 18), transform: nil)
        guideRing = SKShapeNode(path: ringPath.copy(dashingWithPhase: 0, lengths: [6, 6]))
        guideRing.strokeColor = UIColor(white: 1, alpha: 0.72)
        guideRing.fillColor = .clear
        guideRing.lineWidth = 2.5
        guideRing.zPosition = 2010
        guideRing.isHidden = true
        addChild(guideRing)

        fallingNode.zPosition = 2020
        fallingNode.isHidden = true
        addChild(fallingNode)

        spatulaNode.texture = texture("spatula")
        spatulaNode.size = CGSize(width: 152, height: 152)
        // The spatula turns about a point a little above its middle.
        spatulaNode.anchorPoint = CGPoint(x: 0.5, y: 0.58)
        spatulaNode.zPosition = 2030
        spatulaNode.isHidden = true
        addChild(spatulaNode)

        heldNode.zPosition = 2040
        heldNode.isHidden = true
        addChild(heldNode)
    }

    private func layoutStatic() {
        guard built, vw > 0, vh > 0 else { return }
        let tex = texture("bg_kitchen")
        let ts = tex.size()
        if ts.width > 0 && ts.height > 0 {
            let scale = max(vw / ts.width, vh / ts.height)
            bgNode.size = CGSize(width: ts.width * scale, height: ts.height * scale)
        } else {
            bgNode.size = size
        }
        bgNode.position = CGPoint(x: vw / 2, y: vh / 2)
        decorSignature = ""
    }

    /// Draws whatever kitchen decor has been bought. Rebuilt when the set or the size changes.
    private func rebuildDecor(_ owned: [String]) {
        decorLayer.removeAllChildren()
        lightGlows = []
        balloons = []
        shimmer = []
        let top = topInset

        if owned.contains("lights") {
            let cord = CGMutablePath()
            cord.move(to: pt(0, top + 108))
            cord.addQuadCurve(to: pt(vw, top + 108), control: pt(vw * 0.5, top + 134))
            let cordNode = SKShapeNode(path: cord)
            cordNode.strokeColor = UIColor(hex: 0x9C735B)
            cordNode.fillColor = .clear
            cordNode.lineWidth = 2
            decorLayer.addChild(cordNode)
            for i in 1...7 {
                let u = CGFloat(i) / 8
                let lx = u * vw
                let ly = top + 108 + 4 * u * (1 - u) * 26
                let glow = Shapes.circleNode(12, fill: UIColor(red: 1, green: 232 / 255, blue: 135 / 255, alpha: 1))
                glow.position = pt(lx, ly + 4)
                glow.alpha = 0.4
                decorLayer.addChild(glow)
                lightGlows.append(glow)
                let bulb = Shapes.circleNode(5, fill: UIColor(hex: i % 2 == 0 ? 0xFFE680 : 0xFFB8D2))
                bulb.position = pt(lx, ly + 4)
                bulb.zPosition = 0.1
                decorLayer.addChild(bulb)
            }
        }

        if owned.contains("bunting") {
            let colors: [UInt32] = [0xFF9EBB, 0xFFE07D, 0x8CE5C4, 0x8ECBFF, 0xC8B0FA]
            let count = 8
            let bw = vw / CGFloat(count)
            for i in 0..<count {
                let flag = CGMutablePath()
                flag.move(to: pt(CGFloat(i) * bw, top + 94))
                flag.addLine(to: pt(CGFloat(i + 1) * bw, top + 94))
                flag.addLine(to: pt(CGFloat(i) * bw + bw / 2, top + 118))
                flag.closeSubpath()
                let node = SKShapeNode(path: flag)
                node.fillColor = UIColor(hex: colors[i % colors.count])
                node.strokeColor = .white
                node.lineWidth = 1.6
                node.zPosition = 0.2
                decorLayer.addChild(node)
            }
        }

        if owned.contains("balloons") {
            for spot in balloonSpots {
                let holder = SKNode()
                let string = CGMutablePath()
                string.move(to: CGPoint(x: 0, y: -18))
                string.addQuadCurve(to: CGPoint(x: 2, y: -58), control: CGPoint(x: -5, y: -40))
                let stringNode = SKShapeNode(path: string)
                stringNode.strokeColor = UIColor(red: 139 / 255, green: 98 / 255, blue: 72 / 255, alpha: 0.35)
                stringNode.fillColor = .clear
                stringNode.lineWidth = 1.4
                holder.addChild(stringNode)
                let body = SKShapeNode(ellipseOf: CGSize(width: 28, height: 36))
                body.fillColor = UIColor(hex: spot.color)
                body.strokeColor = .white
                body.lineWidth = 2
                body.zPosition = 0.1
                holder.addChild(body)
                let shine = SKShapeNode(ellipseOf: CGSize(width: 7, height: 12))
                shine.fillColor = UIColor(white: 1, alpha: 0.45)
                shine.strokeColor = .clear
                shine.lineWidth = 0
                shine.position = CGPoint(x: -4, y: 6)
                shine.zRotation = 0.3
                shine.zPosition = 0.2
                holder.addChild(shine)
                holder.zPosition = 0.3
                decorLayer.addChild(holder)
                balloons.append(holder)
            }
        }

        if owned.contains("sparkles") {
            for _ in 0..<6 {
                let star = Shapes.sparkleNode(6, fill: UIColor(hex: 0xFFE680))
                star.zPosition = 0.4
                decorLayer.addChild(star)
                shimmer.append(star)
            }
        }
    }

    // MARK: Starting a game

    private func makeLayer(offsetX: CGFloat, lift: CGFloat, w: CGFloat, squash: CGFloat = 1,
                           flop: CGFloat = 0, flopVel: CGFloat = 0, special: SpecialKind? = nil,
                           flip: CGFloat = 1, baseTilt: CGFloat = 0) -> Layer {
        let node = PancakeNode()
        addChild(node)
        return Layer(offsetX: offsetX, lift: lift, w: w, squash: squash, flop: flop, flopVel: flopVel,
                     special: special, flip: flip, baseTilt: baseTilt, node: node)
    }

    private func clearBoard() {
        for layer in stack { layer.node.removeFromParent() }
        stack = []
        for piece in pieces { piece.layer.node.removeFromParent() }
        pieces = []
        for particle in particles { particle.node.removeFromParent() }
        particles = []
        falling = nil
        held = nil
    }

    /// A fresh game: one welcoming pancake already on the plate.
    func resetGame() {
        guard let store = store else { return }
        clearBoard()
        stack.append(makeLayer(offsetX: 0, lift: Rules.pancakeHeight * 0.5, w: Rules.baseWidth))

        combo = 1
        level = 1
        earnedThisRun = 0
        if store.mode != .story { store.customerIdx = 0 }
        dropsMade = 0
        rushLeft = Rules.rushSeconds
        rushClock = 0
        if store.rushTimeLeft != rushLeft { store.rushTimeLeft = rushLeft }

        cameraY = 0
        wobblePhase = 0
        wobbleAmp = 0
        comOffset = 0
        stackTilt = 0
        dangerLevel = 0
        toppleTimer = 0
        toppleMessage = ""
        finalHeight = nil
        plateHappy = 30
        custCheerTimer = 0
        custPopIn = 0

        spatulaX = vw * 0.72
        spatulaDir = -1
        spatulaSpeed = 2.2
        spatulaFlick = 0
        spatulaCooldown = 0
        held = createNextPancake()
        store.result = nil
        syncHUD()
    }

    /// The little three-pancake stack that sits behind the title screen and starts the first game.
    private func bootShowcase() {
        guard store != nil else { return }
        resetGame()
        for layer in stack { layer.node.removeFromParent() }
        stack = []
        for i in 0..<3 {
            let fi = CGFloat(i)
            let even = i % 2 == 0
            stack.append(makeLayer(
                offsetX: (even ? -1 : 1) * fi * 1.4,
                lift: Rules.pancakeHeight * 0.5 + fi * Rules.layerStep,
                w: Rules.baseWidth - fi * 0.8,
                flop: even ? 0.08 : -0.06,
                flip: even ? 1 : -1,
                baseTilt: even ? 0.012 : -0.014))
        }
        syncHUD()
    }

    private func createNextPancake() -> Held {
        dropsMade += 1
        var special: SpecialKind?
        if Rules.isSpecialDrop(dropsMade) {
            special = Bool.random() ? .golden : .honey
        }
        return Held(w: Rules.nextWidth(layers: stack.count),
                    special: special,
                    flip: Bool.random() ? 1 : -1,
                    baseTilt: (CGFloat.random(in: 0...1) - 0.5) * 0.045)
    }

    private func syncHUD() {
        guard let store = store else { return }
        let placed = max(0, stack.count - 1)
        if store.placed != placed { store.placed = placed }
        if store.combo != combo { store.combo = combo }
        if store.level != level { store.level = level }
    }

    private func award(_ stars: Int) {
        guard let store = store, stars > 0 else { return }
        earnedThisRun += stars
        store.save.stars += stars
        store.starPulse += 1
    }

    // MARK: Player actions

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if store?.phase == .playing { drop() }
    }

    func drop() {
        guard let store = store, store.phase == .playing, falling == nil,
              spatulaCooldown <= 0, let holding = held else { return }
        Sound.shared.drop()
        // The drop is judged by what was on screen at the tap: where the pancake was drawn
        // against where the top of the tower was drawn at that moment.
        let dropX = spatulaX + PancakeScene.heldOffsetX
        let aim = stack.isEmpty ? 0 : dropX - stackScreenX(stack.count - 1)
        falling = Falling(x: dropX, y: spatulaScreenY() - 6, vy: 1.5, rot: 0,
                          vrot: (CGFloat.random(in: 0...1) - 0.5) * 0.03,
                          held: holding, missed: false, aimDx: aim)
        held = nil
        spatulaFlick = 1
        spatulaCooldown = 18
    }

    /// Honey Glue: pulls the stack straighter and calms the wobble.
    func useHoney() {
        guard let store = store, store.phase == .playing, store.save.honeyCount > 0 else { return }
        store.save.honeyCount -= 1
        wobbleAmp *= 0.15
        stackTilt = 0
        for i in stack.indices { stack[i].offsetX *= 0.4 }
        Sound.shared.perfect(combo: 6)
        spawnFloatText(vw / 2, vh * 0.45, "STEADIED! 🍯", 0xC97B0E)
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        if lastTime == 0 {
            lastTime = currentTime
            render()
            return
        }
        let dt = min(0.05, max(0, currentTime - lastTime))
        lastTime = currentTime
        clock += dt

        if let store = store {
            switch store.phase {
            case .playing, .toppling, .over:
                simulate(CGFloat(dt))
            case .splash, .paused:
                break
            }
        }
        render()
    }

    private func simulate(_ dt: CGFloat) {
        guard let store = store else { return }
        let f = dt * 60

        if custCheerTimer > 0 { custCheerTimer = max(0, custCheerTimer - f) }
        if custPopIn > 0 { custPopIn = max(0, custPopIn - 0.045 * f) }
        if plateHappy > 0 { plateHappy = max(0, plateHappy - f) }

        // The view scrolls up smoothly as the tower grows.
        let targetCamera = Rules.cameraOffset(layers: stack.count)
        cameraY += (targetCamera - cameraY) * ease(0.08, f)

        if store.phase == .toppling {
            toppleTimer += f
            for i in pieces.indices {
                pieces[i].x += pieces[i].vx * f
                pieces[i].y += pieces[i].vy * f
                pieces[i].vy += 0.42 * f
                pieces[i].rot += pieces[i].vrot * f
                pieces[i].layer.flop += sin(toppleTimer * 0.25) * 0.08 * f
            }
            if toppleTimer >= 72 {
                for piece in pieces { piece.layer.node.removeFromParent() }
                pieces = []
                let message = toppleMessage.isEmpty
                    ? "Oh no! The tower got too wobbly and tumbled over!" : toppleMessage
                finishGame(message)
            }
        }

        if store.phase == .playing {
            let st = currentStability()
            comOffset = st.signedRatio * 40
            dangerLevel = stack.count >= 2 ? min(1, st.worstRatio) : 0

            // The sway speeds up and widens the further off balance the stack is.
            wobblePhase += (0.038 + dangerLevel * 0.065 + min(0.025, CGFloat(stack.count) * 0.0012)) * f
            let baseSway = max(0, CGFloat(stack.count - 2) * 0.85)
            let dangerSway = dangerLevel * dangerLevel * 30
            let targetAmp = min(38, baseSway + dangerSway)
            wobbleAmp += (targetAmp - wobbleAmp) * ease(0.07, f)

            let targetTilt = max(-0.36, min(0.36, st.signedRatio * 0.25))
            stackTilt += (targetTilt - stackTilt) * ease(0.08, f)

            if Rules.topples(st, layers: stack.count, mode: store.mode) {
                triggerTopple(direction: st.leanDir, message: "Whoa! That stack tipped right off balance!", pivot: st.pivotIdx)
            }
        } else {
            wobblePhase += 0.025 * f
        }

        // Squash and the floppy-edge spring settle back to rest.
        let damping = pow(0.80, f)
        for i in stack.indices {
            stack[i].squash += (1 - stack[i].squash) * ease(0.16, f)
            stack[i].flopVel += -stack[i].flop * 0.18 * f
            stack[i].flopVel *= damping
            stack[i].flop += stack[i].flopVel * f
        }

        if store.phase == .playing {
            // The pancake, not the handle, sweeps evenly either side of the middle.
            let margin: CGFloat = 84
            let low = margin - PancakeScene.heldOffsetX
            let high = vw - margin - PancakeScene.heldOffsetX
            spatulaX += spatulaDir * spatulaSpeed * f
            if spatulaX < low {
                spatulaX = low
                spatulaDir = 1
            } else if spatulaX > high {
                spatulaX = high
                spatulaDir = -1
            }
            if spatulaFlick > 0 { spatulaFlick = max(0, spatulaFlick - 0.12 * f) }
            if spatulaCooldown > 0 { spatulaCooldown = max(0, spatulaCooldown - f) }
            if held == nil && falling == nil && spatulaCooldown <= 0 {
                held = createNextPancake()
            }
        }

        stepFalling(f)
        stepParticles(f)

        if store.phase == .playing && store.mode == .rush {
            rushClock += dt
            while rushClock >= 1 && store.phase == .playing {
                rushClock -= 1
                rushLeft -= 1
                store.rushTimeLeft = max(0, rushLeft)
                if rushLeft <= 0 {
                    let placed = max(0, stack.count - 1)
                    award(Rules.rushBonus(placed: placed))
                    finishGame("Time's up! You stacked \(placed) pancakes in 45s!")
                }
            }
        }
    }

    private func stepFalling(_ f: CGFloat) {
        guard let store = store, var fall = falling, !stack.isEmpty else { return }
        fall.vy += 0.56 * f
        fall.y += fall.vy * f
        fall.rot += fall.vrot * f

        let topIdx = stack.count - 1
        let topWidth = stack[topIdx].w
        let topScreenY = (layerY(topIdx) + cameraY) - Rules.pancakeHeight * 0.78
        let topScreenX = stackScreenX(topIdx)

        // The tower sways while the pancake falls; the pancake drifts with it so that it
        // comes down where it was aimed.
        if !fall.missed { fall.x = topScreenX + fall.aimDx }

        if !fall.missed && fall.vy > 0 && fall.y >= topScreenY {
            let dx = fall.aimDx
            let outcome = Rules.landing(dx: dx, topWidth: topWidth)
            if outcome == .miss {
                fall.missed = true
                fall.vrot = dx > 0 ? 0.08 : -0.08
                Sound.shared.tumble()
            } else {
                falling = nil
                land(fall, dx: dx, perfect: outcome == .perfect, topIdx: topIdx, topScreenY: topScreenY)
                return
            }
        }

        if fall.y > vh + 80 {
            falling = nil
            if store.save.cushionCount > 0 {
                store.save.cushionCount -= 1
                Sound.shared.perfect(combo: 5)
                spawnFloatText(vw / 2, vh * 0.55, "SAVED! 🛡️", 0x34B082)
            } else if store.mode == .zen {
                spawnFloatText(vw / 2, vh * 0.55, "Try again! ☁️", 0x4A99C4)
            } else {
                finishGame("Oops! That fluffy pancake slid off the plate.")
            }
            return
        }
        falling = fall
    }

    private func land(_ fall: Falling, dx: CGFloat, perfect: Bool, topIdx: Int, topScreenY: CGFloat) {
        guard let store = store else { return }
        let top = stack[topIdx]
        let prevCom = comOffset

        stack.append(makeLayer(
            offsetX: top.offsetX + dx * Rules.carry(perfect: perfect),
            lift: top.lift + Rules.layerStep,
            w: fall.held.w,
            squash: 0.68,
            flop: -0.9,
            flopVel: 0.28,
            special: fall.held.special,
            flip: fall.held.flip,
            baseTilt: fall.held.baseTilt))

        // A soft jiggle runs down through the top three pancakes.
        for k in 0..<3 {
            let idx = topIdx - k
            if idx >= 0 {
                let fk = CGFloat(k)
                stack[idx].squash = min(stack[idx].squash, 0.84 + fk * 0.045)
                stack[idx].flopVel += (0.24 - fk * 0.06) * (k % 2 == 0 ? 1 : -1)
            }
        }

        if perfect {
            combo += 1
            award(store.save.magnetNext ? 2 : 1)
            wobbleAmp = max(0, wobbleAmp - 4)
            plateHappy = 45
            Sound.shared.perfect(combo: combo)
            Haptics.perfect()
            spawnBurst(fall.x, topScreenY, 0xFFD166, count: 14, kind: .star)
            spawnBurst(fall.x, topScreenY, 0xFF8FB8, count: 8, kind: .heart)
            spawnFloatText(fall.x, topScreenY - 26, Rules.perfectText(combo: combo), 0xFF6B98)
            store.comboPop += 1
        } else {
            combo = 1
            wobbleAmp = min(26, wobbleAmp + abs(dx) * 0.14)
            Sound.shared.plop()
            Haptics.landing()
            spawnBurst(fall.x, topScreenY, 0xFFFDF5, count: 8, kind: .puff)
            spawnFloatText(fall.x, topScreenY - 22, "NICE!", 0xB57B4A)
        }

        if let special = fall.held.special {
            switch special {
            case .golden:
                award(2)
                Sound.shared.levelUp()
                spawnBurst(fall.x, topScreenY, 0xFFD166, count: 18, kind: .star)
                spawnFloatText(fall.x, topScreenY - 46, "GOLDEN! +2 ⭐", 0xD98E04)
            case .honey:
                // A sticky honey pancake pulls the stack straight and calms the wobble.
                wobbleAmp *= 0.25
                stackTilt *= 0.25
                for i in stack.indices { stack[i].offsetX *= 0.6 }
                Sound.shared.perfect(combo: 4)
                spawnBurst(fall.x, topScreenY, 0xFFE082, count: 14, kind: .heart)
                spawnFloatText(fall.x, topScreenY - 46, "HONEY STEADY! 🍯", 0xC97B0E)
            }
        }

        checkOrder()

        let placed = stack.count - 1
        let newLevel = Rules.level(placed: placed)
        if newLevel > level {
            level = newLevel
            award(1)
            spatulaSpeed = Rules.spatulaSpeed(level: level)
            Sound.shared.levelUp()
            spawnBurst(vw / 2, vh * 0.35, 0xFFD166, count: 16, kind: .star)
            spawnFloatText(vw / 2, vh * 0.32, "LEVEL \(level)! +1 ⭐", 0x37B38E)
            store.comboPop += 1
        }

        // A pat on the back for pulling a leaning tower straight again.
        let post = currentStability()
        if stack.count >= 4 && abs(prevCom) > 18 && abs(post.com) < abs(prevCom) - 4 {
            spawnFloatText(fall.x, topScreenY - 46, "BALANCED! ✨", 0x34B082)
            plateHappy = 35
        }

        syncHUD()

        if Rules.topples(post, layers: stack.count, mode: store.mode)
            || Rules.overhangs(dx: dx, topWidth: top.w, mode: store.mode) {
            let pivot = post.pivotIdx > 0 ? min(topIdx + 1, post.pivotIdx) : topIdx + 1
            triggerTopple(direction: dx != 0 ? dx : post.leanDir,
                          message: "Whoa! That pancake hung too far off the edge!",
                          pivot: pivot)
        }
    }

    private func checkOrder() {
        guard let store = store else { return }
        let placed = max(0, stack.count - 1)
        let order = Rules.order(at: store.customerIdx)
        guard placed >= order.target else { return }

        award(order.bonus)
        Sound.shared.levelUp()
        spawnBurst(vw / 2, vh * 0.3, 0xFFD166, count: 18, kind: .star)
        spawnBurst(vw / 2, vh * 0.3, 0xFF8FB8, count: 12, kind: .heart)
        spawnFloatText(vw / 2, vh * 0.27, "\(order.emoji) YUM! +\(order.bonus) ⭐", 0xD9487A)
        if let id = order.id { store.save.markCleared(id) }
        custCheerTimer = 58
        custPopIn = 1.0
        store.customerIdx += 1
        store.cheer += 1
        store.comboPop += 1
    }

    // MARK: Falling over and finishing

    private func triggerTopple(direction: CGFloat, message: String, pivot: Int?) {
        guard let store = store, store.phase == .playing, !stack.isEmpty else { return }
        store.phase = .toppling
        let dir: CGFloat = direction >= 0 ? 1 : -1
        toppleTimer = 0
        toppleMessage = message
        Sound.shared.tumble()
        Haptics.topple()

        let topIdx = stack.count - 1
        spawnFloatText(stackScreenX(topIdx), (layerY(topIdx) + cameraY) - 44, "TIMBER!! 🥞", 0xFF5C8A)

        // Break at the joint that gave way, so what falls is what was overhanging.
        var pivotIdx = max(1, Int((CGFloat(stack.count) * 0.28).rounded(.down)))
        if let chosen = pivot {
            pivotIdx = max(1, min(stack.count - 1, chosen))
        }
        finalHeight = max(0, stack.count - 1)

        pieces = []
        if pivotIdx < stack.count {
            for i in pivotIdx..<stack.count {
                var layer = stack[i]
                let heightFactor = CGFloat(i - pivotIdx + 1)
                let x = stackScreenX(i)
                let y = layerY(i) + cameraY
                let rot = layer.baseTilt + stackTilt * (CGFloat(i) / CGFloat(stack.count))
                layer.baseTilt = 0
                layer.flop = (CGFloat.random(in: 0...1) - 0.5) * 0.5
                layer.node.zPosition = 900 + CGFloat(i) * 0.5
                pieces.append(Piece(
                    layer: layer,
                    isTop: i == stack.count - 1,
                    x: x,
                    y: y,
                    vx: dir * (1.5 + heightFactor * 0.95 + CGFloat.random(in: 0...0.9)),
                    vy: -1.8 - heightFactor * 0.25 + (CGFloat.random(in: 0...1) - 0.5) * 0.8,
                    rot: rot,
                    vrot: dir * (0.04 + heightFactor * 0.012 + CGFloat.random(in: 0...0.025))))
            }
            stack = Array(stack[0..<pivotIdx])
        }
    }

    private func finishGame(_ message: String) {
        guard let store = store, store.phase != .over else { return }
        let standing = max(0, stack.count - 1)
        var total = standing
        if let toppled = finalHeight, toppled > standing { total = toppled }
        finalHeight = nil

        if total > store.save.best { store.save.best = total }
        if store.save.magnetNext { store.save.magnetNext = false }
        store.result = GameResult(pancakes: total, earned: earnedThisRun, best: store.save.best, message: message)
        store.phase = .over
    }

    // MARK: Sparkles and words

    private func spawnBurst(_ x: CGFloat, _ y: CGFloat, _ color: UInt32, count: Int, kind: ParticleKind) {
        let fill = UIColor(hex: color)
        for _ in 0..<count {
            let angle = CGFloat.random(in: 0...(2 * CGFloat.pi))
            let speed = 1.6 + CGFloat.random(in: 0...4.5)
            let r = 4 + CGFloat.random(in: 0...5)
            let node: SKNode
            switch kind {
            case .star:
                node = Shapes.sparkleNode(r * 1.5, fill: fill)
            case .heart:
                node = Shapes.heartNode(r * 1.1, fill: fill, stroke: UIColor(hex: 0xD9487A))
            case .puff:
                node = Shapes.circleNode(r, fill: fill)
            }
            node.zPosition = 2100
            node.position = pt(x, y)
            addChild(node)
            particles.append(Particle(node: node, x: x, y: y,
                                      vx: cos(angle) * speed,
                                      vy: sin(angle) * speed - 2,
                                      life: 28 + CGFloat.random(in: 0...18),
                                      maxLife: 46))
        }
    }

    private func stepParticles(_ f: CGFloat) {
        if particles.isEmpty { return }
        var alive: [Particle] = []
        alive.reserveCapacity(particles.count)
        for var p in particles {
            p.x += p.vx * f
            p.y += p.vy * f
            p.vy += 0.16 * f
            p.life -= f
            if p.life > 0 {
                p.node.position = pt(p.x, p.y)
                p.node.alpha = max(0, min(1, p.life / p.maxLife))
                alive.append(p)
            } else {
                p.node.removeFromParent()
            }
        }
        particles = alive
    }

    private func spawnFloatText(_ x: CGFloat, _ y: CGFloat, _ text: String, _ color: UInt32) {
        let label = RimmedLabel()
        label.set(text, size: 22, color: UIColor(hex: color))
        let clampedX = max(70, min(vw - 70, x))
        label.position = pt(clampedX, y)
        label.zPosition = 2200
        addChild(label)
        let rise = SKAction.moveBy(x: 0, y: 67, duration: 0.9)
        let fade = SKAction.fadeOut(withDuration: 0.9)
        label.run(SKAction.sequence([SKAction.group([rise, fade]), SKAction.removeFromParent()]))
    }

    // MARK: Drawing

    private func render() {
        guard built, let store = store, vw > 0, vh > 0 else { return }
        let t = CGFloat(clock / 0.9)
        let phase = store.phase

        // Floating hearts and twinkles in the background.
        for (i, spot) in heartSpots.enumerated() where i < ambientHearts.count {
            ambientHearts[i].position = pt(spot.x * vw, spot.y * vh + sin(t + spot.phase) * 7)
        }
        for (i, spot) in sparkleSpots.enumerated() where i < ambientSparkles.count {
            let pulse = 0.6 + 0.4 * sin(t * 1.4 + CGFloat(i))
            ambientSparkles[i].position = pt(spot.x * vw, spot.y * vh)
            ambientSparkles[i].setScale(pulse)
        }

        // Kitchen decor.
        let signature = store.save.unlockedDecor.joined(separator: ",") + "|\(Int(vw))x\(Int(vh))|\(Int(topInset))"
        if signature != decorSignature {
            decorSignature = signature
            rebuildDecor(store.save.unlockedDecor)
        }
        for (i, glow) in lightGlows.enumerated() {
            let g = 0.72 + 0.28 * sin(t * 2.1 + CGFloat(i + 1))
            glow.alpha = g * 0.55
        }
        for (i, balloon) in balloons.enumerated() where i < balloonSpots.count {
            let spot = balloonSpots[i]
            balloon.position = pt(spot.x * vw, spot.y * vh + sin(t * 1.1 + spot.phase) * 8)
        }
        for (i, star) in shimmer.enumerated() {
            let fi = CGFloat(i)
            let sx = (fi * 79 + t * 14).truncatingRemainder(dividingBy: max(1, vw))
            let sy = (0.18 + fi * 0.11) * vh + sin(t + fi) * 14
            star.position = pt(sx, sy)
            star.setScale(max(0.3, (6 + 3 * sin(t * 2 + fi)) / 6))
        }

        renderCustomer(store)

        // Plate, nudged down as the view scrolls up the tower.
        let plateY = plateSurfaceY() + cameraY
        let bounce = plateHappy > 0 ? sin(plateHappy * 0.35) * 2.5 : 0
        let pw = min(vw * 0.86, 336)
        let ph = pw * (292.0 / 520.0)
        plateNode.size = CGSize(width: pw, height: ph)
        plateNode.position = pt(vw / 2, plateY + ph * 0.06 + bounce)
        plateShadow.position = pt(vw / 2, plateY + 36)
        plateShadow.xScale = (pw * 0.88) / 100
        plateShadow.yScale = 1

        // The stack, bottom to top, leaning a little more with every layer.
        let flavorTexture = texture(PancakeFlavor.spriteName(for: store.save.activeFlavor))
        let goldenTexture = texture("pancake_unicorn")
        let crownTexture = texture("crown")
        let showPeek = store.save.activeFlavor != "classic"
        let sway = sin(wobblePhase)
        for i in stack.indices {
            let layer = stack[i]
            let isTop = (i == stack.count - 1) && phase != .toppling
            let hFrac = CGFloat(i) / CGFloat(max(1, stack.count))
            let tilt = stackTilt * hFrac * 1.15 + sway * (wobbleAmp * 0.0045 * hFrac)
            layer.node.position = pt(stackScreenX(i), layerY(i) + cameraY)
            layer.node.zPosition = 10 + CGFloat(i) * 0.5
            layer.node.apply(width: layer.w, isTop: isTop,
                             flavor: layer.special != nil ? goldenTexture : flavorTexture,
                             crownTexture: crownTexture, showPeek: showPeek, special: layer.special,
                             squash: layer.squash, flip: layer.flip,
                             rotation: tilt + layer.baseTilt, flop: layer.flop)
        }

        for piece in pieces {
            let layer = piece.layer
            layer.node.position = pt(piece.x, piece.y)
            layer.node.apply(width: layer.w, isTop: piece.isTop,
                             flavor: layer.special != nil ? goldenTexture : flavorTexture,
                             crownTexture: crownTexture, showPeek: showPeek, special: layer.special,
                             squash: layer.squash, flip: layer.flip,
                             rotation: piece.rot, flop: layer.flop)
        }

        // Balance meter.
        if phase == .playing && stack.count >= 3 {
            meter.isHidden = false
            meter.position = pt(vw / 2, vh - 104 - bottomInset)
            let wobbly = dangerLevel > 0.72
            meterBar.strokeColor = UIColor(hex: wobbly ? 0xFF6B98 : 0xE5CFC0)
            let norm = max(-1, min(1, comOffset / 40))
            meterDot.position = CGPoint(x: norm * (128 * 0.44), y: 0)
            meterDot.fillColor = UIColor(hex: wobbly ? 0xFF5C8A : (dangerLevel > 0.45 ? 0xFFB347 : 0x5BD3A6))
            meterDot.setScale(wobbly ? 1 + CGFloat(sin(clock * 1000 / 70)) * 0.2 : 1)
            meterLabel.isHidden = dangerLevel <= 0.68
        } else {
            meter.isHidden = true
        }

        // Landing guide above the top pancake.
        if phase == .playing && !stack.isEmpty {
            let topIdx = stack.count - 1
            guideRing.isHidden = false
            guideRing.position = pt(stackScreenX(topIdx), (layerY(topIdx) + cameraY) - Rules.pancakeHeight * 1.45)
        } else {
            guideRing.isHidden = true
        }

        if let fall = falling {
            let flutter = -min(1.15, max(0.15, fall.vy * 0.095)) + CGFloat(sin(clock * 1000 / 55)) * 0.18
            fallingNode.isHidden = false
            fallingNode.position = pt(fall.x, fall.y)
            fallingNode.apply(width: fall.held.w, isTop: false,
                              flavor: fall.held.special != nil ? goldenTexture : flavorTexture,
                              crownTexture: crownTexture, showPeek: false, special: fall.held.special,
                              squash: 1, flip: fall.held.flip,
                              rotation: fall.rot + fall.held.baseTilt, flop: flutter)
        } else {
            fallingNode.isHidden = true
        }

        // Spatula, with the next pancake draped over its blade.
        if phase == .playing || phase == .paused {
            let sy = spatulaScreenY()
            let tilt = (spatulaDir > 0 ? 0.04 : -0.05) - spatulaFlick * 0.28
            spatulaNode.isHidden = false
            spatulaNode.position = pt(spatulaX + 34, sy - 34)
            spatulaNode.zRotation = -tilt
            if let holding = held {
                let drape = 0.28 + CGFloat(sin(clock * 1000 / 160)) * 0.12
                heldNode.isHidden = false
                heldNode.position = pt(spatulaX + PancakeScene.heldOffsetX, sy - 4 - spatulaFlick * 10)
                heldNode.apply(width: holding.w, isTop: false,
                               flavor: holding.special != nil ? goldenTexture : flavorTexture,
                               crownTexture: crownTexture, showPeek: false, special: holding.special,
                               squash: 1, flip: holding.flip,
                               rotation: spatulaDir * -0.055 + holding.baseTilt, flop: drape)
            } else {
                heldNode.isHidden = true
            }
        } else {
            spatulaNode.isHidden = true
            heldNode.isHidden = true
        }
    }

    /// The friend waiting at the counter: bobs, bounces faster when nearly fed, jumps on a finished order.
    private func renderCustomer(_ store: GameStore) {
        let order = Rules.order(at: store.customerIdx)
        let tex = texture(order.spriteName)
        if customerNode.texture !== tex { customerNode.texture = tex }
        let ts = tex.size()
        let ratio = ts.width > 0 ? ts.height / ts.width : 1

        let placed = max(0, stack.count - 1)
        let almostDone = placed >= order.target - 1
        let t = CGFloat(clock * 1000 / (almostDone ? 180 : 380))
        let bob = sin(t) * (almostDone ? 5.5 : 3)
        let jump = custCheerTimer > 0 ? abs(sin(custCheerTimer * 0.28)) * 22 : 0
        let popOffset = custPopIn * custPopIn * 55

        let cw = min(vw * 0.36, 148)
        let ch = cw * ratio
        let cx = vw * 0.77
        let counterEdgeY = vh * 0.706 + min(cameraY * 0.14, 18)
        let topY = counterEdgeY - ch * 0.85 + bob - jump + popOffset
        customerNode.size = CGSize(width: cw, height: ch)
        customerNode.position = pt(cx, topY + ch / 2)

        if almostDone && custCheerTimer <= 0 && store.phase != .splash {
            customerHeart.isHidden = false
            customerHeart.position = pt(cx + cw * 0.34, topY + ch * 0.12 + sin(t * 1.3) * 4)
        } else {
            customerHeart.isHidden = true
        }
    }
}
