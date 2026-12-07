import Foundation

// The fold of an open iPhone Duo crosses the stage as a thin strip. Nothing should sit on it:
// orbs spawn clear of it, moving orbs bounce off it, and a Duel gives each player one side of it.

extension StageRect {
    /// True when the strip runs left to right, so the stage is split into a top and a bottom.
    var runsAcross: Bool { w > h }
}

enum Fold {
    /// The least room a side of the fold needs before the game treats it as a place to play.
    static let minimumSide = 120.0

    /// The fold, if it really divides a stage of this size into two usable sides.
    static func usable(_ fold: StageRect?, width: Double, height: Double) -> StageRect? {
        guard let f = fold, f.w >= 0, f.h >= 0 else { return nil }
        if f.runsAcross {
            guard f.y >= minimumSide, height - (f.y + f.h) >= minimumSide else { return nil }
            return StageRect(x: 0, y: f.y, w: width, h: f.h)
        }
        guard f.x >= minimumSide, width - (f.x + f.w) >= minimumSide else { return nil }
        return StageRect(x: f.x, y: 0, w: f.w, h: height)
    }

    /// The two sides of the fold inside `bounds`: top then bottom, or left then right.
    static func sides(_ f: StageRect, in b: StageRect) -> (StageRect, StageRect) {
        if f.runsAcross {
            return (StageRect(x: b.x, y: b.y, w: b.w, h: max(0, f.y - b.y)),
                    StageRect(x: b.x, y: f.y + f.h, w: b.w, h: max(0, b.y + b.h - f.y - f.h)))
        }
        return (StageRect(x: b.x, y: b.y, w: max(0, f.x - b.x), h: b.h),
                StageRect(x: f.x + f.w, y: b.y, w: max(0, b.x + b.w - f.x - f.w), h: b.h))
    }

    /// The side with more room, which is where menus and the countdown go. A tie goes to the bottom or the right.
    static func mainSide(_ f: StageRect, in b: StageRect) -> StageRect {
        let s = sides(f, in: b)
        return s.0.w * s.0.h > s.1.w * s.1.h ? s.0 : s.1
    }

    /// Moves a round thing of radius `pad` off the fold, to the nearer side that has room for it.
    static func clear(x: Double, y: Double, pad: Double, fold: StageRect?, in b: StageRect) -> (x: Double, y: Double) {
        guard let f = fold else { return (x, y) }
        if f.runsAcross {
            let lo = f.y - pad, hi = f.y + f.h + pad
            guard y > lo, y < hi else { return (x, y) }
            let roomAbove = lo - pad >= b.y, roomBelow = hi + pad <= b.y + b.h
            if roomAbove && (!roomBelow || y - lo <= hi - y) { return (x, lo) }
            return roomBelow ? (x, hi) : (x, y)
        }
        let lo = f.x - pad, hi = f.x + f.w + pad
        guard x > lo, x < hi else { return (x, y) }
        let roomLeft = lo - pad >= b.x, roomRight = hi + pad <= b.x + b.w
        if roomLeft && (!roomRight || x - lo <= hi - x) { return (lo, y) }
        return roomRight ? (hi, y) : (x, y)
    }

    /// Turns a moving orb back when it reaches the fold.
    static func bounce(_ o: Orb, pad: Double, fold: StageRect?) {
        guard let f = fold else { return }
        if f.runsAcross {
            let lo = f.y - pad, hi = f.y + f.h + pad
            guard o.y > lo, o.y < hi else { return }
            if o.y - lo <= hi - o.y { o.y = lo; o.vy = -abs(o.vy) } else { o.y = hi; o.vy = abs(o.vy) }
        } else {
            let lo = f.x - pad, hi = f.x + f.w + pad
            guard o.x > lo, o.x < hi else { return }
            if o.x - lo <= hi - o.x { o.x = lo; o.vx = -abs(o.vx) } else { o.x = hi; o.vx = abs(o.vx) }
        }
    }
}
