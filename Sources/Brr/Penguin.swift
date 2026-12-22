import SwiftUI

func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(b, max(a, x)) }
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func smooth(_ t: Double) -> Double { let x = clamp(t); return x * x * (3 - 2 * x) }
func outCubic(_ t: Double) -> Double { 1 - pow(1 - clamp(t), 3) }
func hash(_ i: Int) -> Double { let v = sin(Double(i) * 127.1 + 11.7) * 43758.5453; return v - v.rounded(.down) }

typealias RGB = (Double, Double, Double)
func rgb(_ c: RGB) -> Color { Color(red: c.0, green: c.1, blue: c.2) }
func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { (mix(a.0, b.0, t), mix(a.1, b.1, t), mix(a.2, b.2, t)) }

let ink = rgb((0.09, 0.13, 0.27)), snow = rgb((0.96, 0.98, 1)), beak = rgb((1, 0.66, 0.13)), berry = rgb((0.87, 0.19, 0.34))
let shade = rgb((0.24, 0.32, 0.56)), ice = rgb((0.76, 0.90, 0.98))

struct Pose {
    var sx = 1.0, sy = 1.0, rot = 0.0      // squash, stretch, lean (radians)
    var flap = 18.0                        // flipper angle, degrees from the body
    var flame = 0.0, wind = 0.0, heat = 0.0
    var look = CGSize.zero                 // -1...1
    var goggles = 0.0                      // 0 = off, 1 = on
    var blink = false, worried = false
}

/// Drawn with its feet at (0, 0), about 190 pt tall.
func drawPenguin(_ ctx: GraphicsContext, at p: CGPoint, scale: Double = 1, pose o: Pose, time: Double) {
    var g = ctx
    g.translateBy(x: p.x, y: p.y); g.scaleBy(x: scale, y: scale)
    g.translateBy(x: 0, y: -90); g.rotate(by: .radians(o.rot)); g.translateBy(x: 0, y: 90)
    g.scaleBy(x: o.sx, y: o.sy)
    func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path { Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)) }
    func pill(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path { Path(roundedRect: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), cornerRadius: min(w, h) / 2) }

    // Jetpack: two tanks behind the body, flames underneath.
    for s in [-1.0, 1.0] {
        if o.flame > 0.02 {
            for (k, c) in [(1.0, rgb((1, 0.42, 0.16))), (0.66, beak), (0.34, Color.white)] {
                let len = 92 * k * o.flame * (0.86 + 0.14 * sin(time * 47 + s * 2 + k * 5)), w = 25 * k * (0.7 + 0.3 * o.flame)
                var f = Path(); let x = s * 63
                f.move(to: CGPoint(x: x - w / 2, y: -34))
                f.addQuadCurve(to: CGPoint(x: x + sin(time * 31 + s) * 4, y: -34 + len), control: CGPoint(x: x - w * 0.75, y: -34 + len * 0.45))
                f.addQuadCurve(to: CGPoint(x: x + w / 2, y: -34), control: CGPoint(x: x + w * 0.75, y: -34 + len * 0.45))
                g.fill(f, with: .color(c))
            }
        }
        g.fill(Path(roundedRect: CGRect(x: s * 63 - 13, y: -48, width: 26, height: 14), cornerRadius: 4), with: .color(shade))
        g.fill(pill(s * 63, -84, 36, 84), with: .color(rgb((0.93, 0.95, 1))))
        g.fill(pill(s * 63 + s * 8, -88, 7, 50), with: .color(.white))
        g.fill(pill(s * 63, -72, 36, 9), with: .color(beak))
    }
    // Flippers hinge at the shoulder.
    for s in [-1.0, 1.0] {
        var f = g; f.translateBy(x: s * 54, y: -112); f.rotate(by: .degrees(-s * o.flap))
        var w = Path(); w.move(to: CGPoint(x: -s * 12, y: -8))
        w.addQuadCurve(to: CGPoint(x: s * 10, y: 72), control: CGPoint(x: s * 34, y: 18))
        w.addQuadCurve(to: CGPoint(x: -s * 14, y: 22), control: CGPoint(x: -s * 8, y: 62)); w.closeSubpath()
        f.fill(w, with: .color(shade))
    }
    for s in [-1.0, 1.0] { g.fill(oval(s * 27, -4 + o.wind * 5, 46, 19), with: .color(beak)) }
    // Body
    var b = Path(); b.move(to: CGPoint(x: 0, y: -186))
    b.addCurve(to: CGPoint(x: 68, y: -62), control1: CGPoint(x: 52, y: -186), control2: CGPoint(x: 62, y: -124))
    b.addCurve(to: CGPoint(x: 0, y: -4), control1: CGPoint(x: 74, y: -18), control2: CGPoint(x: 42, y: -4))
    b.addCurve(to: CGPoint(x: -68, y: -62), control1: CGPoint(x: -42, y: -4), control2: CGPoint(x: -74, y: -18))
    b.addCurve(to: CGPoint(x: 0, y: -186), control1: CGPoint(x: -62, y: -124), control2: CGPoint(x: -52, y: -186))
    g.fill(b, with: .color(ink))
    g.fill(oval(0, -56, 100, 96), with: .color(.white))
    let sweatLayer = g
    // Face
    for s in [-1.0, 1.0] { g.fill(oval(s * 21, -128, 50, 54), with: .color(.white)) }
    for s in [-1.0, 1.0] {
        let x = s * 18 + o.look.width * 5, y = -130 + o.look.height * 5
        if o.heat > 0.85 {                              // exhausted: lids sag outwards
            var l = Path(); l.move(to: CGPoint(x: x - s * 8, y: y - 5)); l.addQuadCurve(to: CGPoint(x: x + s * 9, y: y + 4), control: CGPoint(x: x + s * 2, y: y - 4))
            g.stroke(l, with: .color(ink), style: .init(lineWidth: 4.5, lineCap: .round))
        } else if o.blink {
            var l = Path(); l.move(to: CGPoint(x: x - 8, y: y)); l.addQuadCurve(to: CGPoint(x: x + 8, y: y), control: CGPoint(x: x, y: y + 6))
            g.stroke(l, with: .color(ink), style: .init(lineWidth: 4, lineCap: .round))
        } else {
            let k = o.worried ? 1.25 : 1.0
            g.fill(oval(x, y, 15 * k, 19 * k), with: .color(ink)); g.fill(oval(x + 3, y - 5, 6, 6), with: .color(.white))
        }
        g.fill(oval(s * 36, -110, 17, 10), with: .color(rgb((1, 0.45, 0.5)).opacity(0.45 + 0.45 * o.heat)))
    }
    if o.heat > 0.7 || o.worried { g.fill(oval(0, -104, 20, 19), with: .color(rgb((0.62, 0.16, 0.24)))) }
    var k = Path(); k.move(to: CGPoint(x: -14, y: -117)); k.addQuadCurve(to: CGPoint(x: 14, y: -117), control: CGPoint(x: 0, y: -128))
    k.addQuadCurve(to: CGPoint(x: -14, y: -117), control: CGPoint(x: 0, y: o.heat > 0.7 || o.worried ? -106 : o.flame > 0.3 ? -90 : -98))
    g.fill(k, with: .color(beak))
    // Scarf, with a tail that follows the wind
    g.fill(pill(0, -90, 128, 20), with: .color(berry))
    let sway = sin(time * (3 + 9 * o.wind)) * (4 + 7 * o.wind)
    var tail = Path(); tail.move(to: CGPoint(x: 28, y: -90))
    tail.addQuadCurve(to: CGPoint(x: mix(38, 96, o.wind) + sway, y: mix(-38, o.worried ? -160 : -64, o.wind) + sway * 0.4), control: CGPoint(x: mix(44, 62, o.wind), y: mix(-68, o.worried ? -104 : -98, o.wind) - sway))
    g.stroke(tail, with: .color(berry), style: .init(lineWidth: 17, lineCap: .round))
    if o.goggles > 0.01 {
        g.translateBy(x: 0, y: -34 * (1 - o.goggles)); g.opacity = o.goggles
        g.fill(pill(0, -154, 90, 9), with: .color(shade))
        for s in [-1.0, 1.0] {
            g.fill(oval(s * 20, -156, 38, 31), with: .color(beak)); g.fill(oval(s * 20, -156, 27, 21), with: .color(ice))
            g.fill(oval(s * 20 - 5, -160, 8, 5), with: .color(.white))
        }
    }
    g = sweatLayer
    if o.heat > 0.55 {
        for (i, (x, y)) in [(-60.0, -150.0), (62, -140), (50, -172)].enumerated() {
            let c = (time * 0.7 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
            g.fill(oval(x, y + c * 34, 9, 14), with: .color(rgb((0.35, 0.72, 0.98)).opacity(1 - c)))
        }
    }
}

func puff(_ g: GraphicsContext, _ p: CGPoint, age: Double, seed: Int, scale: Double = 1) {
    guard age > 0, age < 1 else { return }
    // Opaque puffs that swell and then shrink: no seams where they overlap.
    let r = 40 * sin(.pi * pow(age, 0.55)) * scale * (0.7 + 0.6 * hash(seed))
    let q = CGPoint(x: p.x + (hash(seed + 7) - 0.5) * 60 * age, y: p.y + 30 * age)
    g.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)), with: .color(.white))
}

/// Everything on screen is a pure function of this and the clock, so any frame can be rendered for a check.
struct Flight: Equatable {
    var up = false, since = -100.0, overlay = false
    var alt0 = 0.0, y0 = 0.0, scroll0 = 0.0          // where the last flight was when it got interrupted
    static let lift = 0.55, land = 1.15

    struct Frame { var alt = 0.0, y = 0.0, scroll = 0.0, pose = Pose(), hidden = false, dip = 0.0, landed = -1.0, lifted = -1.0 }

    func frame(_ now: Double) -> Frame {
        let t = now - since; var f = Frame()
        if up {
            let back = overlay ? 2.35 : 1.5, fly = t - Self.lift
            f.alt = mix(alt0, 1, smooth(fly / 1.9))
            let r = max(0, t - 0.7); f.scroll = scroll0 + (r < 1 ? 160 * r * r : 320 * r - 160)
            f.pose.goggles = max(alt0, smooth(t / 0.3))
            if t < Self.lift {                                   // crouch, sputter, shake
                let c = outCubic(t / 0.4) * (1 - alt0)
                f.pose.sy = 1 - 0.2 * c; f.pose.sx = 1 + 0.13 * c; f.pose.flap = 18 - 14 * c
                f.pose.flame = smooth((t - 0.2) / 0.35) * (0.35 + 0.2 * sin(t * 70)); f.pose.rot = sin(t * 85) * 0.02 * c
                f.pose.look = CGSize(width: 0, height: -c); f.y = y0; f.dip = 7 * c
            } else if t < back {                                 // gone
                f.hidden = overlay; f.lifted = fly
                f.y = overlay ? y0 : y0 * (1 - smooth(fly)) - 150 * sin(.pi * clamp(fly / (back - Self.lift)))
                f.pose.sy = 1.16; f.pose.sx = 0.9; f.pose.flame = 1.2; f.pose.flap = 4; f.pose.wind = 1
                f.dip = -16 * exp(-2.6 * fly) * cos(8 * fly)
            } else {                                             // swoops back in and hovers
                let s = t - back, spring = exp(-3.6 * s) * cos(5.2 * s)
                f.lifted = fly
                f.y = (overlay ? 470 : 0) * spring + sin(now * 2.1) * 9 * smooth(s)
                f.pose.flame = 0.72 + 0.3 * abs(spring) + 0.06 * sin(now * 9); f.pose.wind = 0.8
                f.pose.sy = 1 + 0.12 * spring; f.pose.sx = 1 - 0.08 * spring
                f.pose.flap = 42 * outCubic(s * 2) + 8 * sin(now * 4.2); f.pose.rot = sin(now * 1.3) * 0.06
            }
        } else {
            let fall = smooth((t - 0.15) / (Self.land - 0.15))
            f.alt = mix(alt0, 0, fall); f.scroll = scroll0 - 620 * alt0 * fall
            let s = t - Self.land
            if s < 0 {
                f.y = y0 * (1 - fall) - 26 * sin(.pi * clamp(t / Self.land)) * alt0
                f.pose.flame = max(0, 0.6 - t * 2.4) * alt0; f.pose.worried = alt0 > 0.3; f.pose.goggles = 1
                f.pose.flap = mix(18, 105 + 34 * sin(now * 34), alt0); f.pose.wind = alt0
                f.pose.rot = sin(now * 11) * 0.09 * alt0; f.pose.look = CGSize(width: 0, height: alt0)
            } else {
                let q = alt0 * exp(-5.5 * s) * cos(15 * s)
                f.landed = alt0 > 0.3 ? s : -1; f.pose.goggles = alt0 * (1 - smooth((s - 0.7) / 0.35))
                f.pose.sy = 1 - 0.3 * q; f.pose.sx = 1 + 0.2 * q; f.pose.flap = 18 + 60 * abs(q)
                f.dip = 24 * alt0 * exp(-2.4 * s) * sin(8 * s)
                f.pose.sy += 0.012 * sin(now * 2)               // breathing
                f.pose.flap += 2 * sin(now * 2)
            }
        }
        return f
    }
    func flipped(_ now: Double, overlay: Bool, instant: Bool) -> Flight {
        let f = frame(now)
        return instant ? Flight(up: !up, since: now - 100, alt0: up ? 1 : 0)
            : Flight(up: !up, since: now, overlay: overlay, alt0: f.alt, y0: f.hidden ? -400 : f.y, scroll0: f.scroll)
    }
}

struct SceneArt {
    let heat: Double, flight: Flight, look: CGSize, poke: Double

    static func feet(_ s: CGSize) -> CGPoint { CGPoint(x: s.width / 2, y: s.height - 206) }

    func draw(_ g: GraphicsContext, _ s: CGSize, _ now: Double) {
        let f = flight.frame(now), W = s.width, H = s.height, feet = Self.feet(s)
        let day = heat < 0.5 ? mix((0.60, 0.86, 0.99), (0.99, 0.84, 0.62), heat * 2) : mix((0.99, 0.84, 0.62), (1, 0.60, 0.42), heat * 2 - 1), low = mix((0.86, 0.96, 1), (1, 0.84, 0.62), heat)
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [rgb(mix(day, (0.10, 0.10, 0.34), f.alt)), rgb(mix(low, (0.32, 0.30, 0.74), f.alt))]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: H)))
        func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path { Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)) }
        func wrap(_ v: Double, _ m: Double) -> Double { let r = v.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }

        func clear(_ y: Double) -> Double { mix(1, smooth((y - 165) / 80), f.alt) } // keep the heading readable
        if f.alt > 0.05 {
            for i in 0..<34 {
                let y = wrap(hash(i) * H + f.scroll * 0.12, H), r = 1.5 + 2.5 * hash(i + 50)
                g.fill(oval(hash(i + 99) * W, y, r, r), with: .color(.white.opacity(clear(y) * f.alt * (0.55 + 0.45 * sin(now * 2 + Double(i))))))
            }
            for i in 0..<9 where f.alt > 0.4 {
                let y = wrap(hash(i + 200) * H + f.scroll * 3.4, H + 200) - 100
                g.fill(Path(roundedRect: CGRect(x: hash(i + 300) * W, y: y, width: 3, height: 70), cornerRadius: 1.5), with: .color(.white.opacity(clear(y) * 0.32 * (f.alt - 0.4))))
            }
        }
        for i in 0..<5 {
            let d = 0.6 + 0.5 * hash(i + 20), y = wrap(hash(i + 40) * (H + 160) * 0.55 + Double(i) * 60 + f.scroll * d, H + 160) - 80
            let x = wrap(hash(i + 60) * W + now * 5 * d, W + 200) - 100
            var c = g; c.opacity = mix(0.85, 0.5, f.alt) * clear(y - 30 * d)
            if f.alt < 0.5 && y > H * 0.5 { c.opacity *= f.alt * 2 }
            var blob = Path(); for (dx, dy, r) in [(-34.0, 6.0, 38.0), (0, -8, 56), (36, 5, 42)] { blob.addPath(oval(x + dx * d, y + dy * d, r * 1.3 * d, r * d)) }
            c.fill(blob, with: .color(.white))
        }

        // Sea and floe sink out of frame as the camera climbs.
        let sea = feet.y + 12 + f.alt * (H * 0.9)
        func wave(_ y: Double, _ c: RGB, _ hot: RGB, _ ph: Double) {
            guard y < H + 10 else { return }
            var p = Path(); p.move(to: CGPoint(x: 0, y: H)); p.addLine(to: CGPoint(x: 0, y: y))
            for x in stride(from: 0.0, through: W + 12, by: 12) { p.addLine(to: CGPoint(x: x, y: y + sin(x / 30 + ph) * 5 + sin(x / 17 - ph * 0.7) * 2)) }
            p.addLine(to: CGPoint(x: W, y: H)); p.closeSubpath(); g.fill(p, with: .color(rgb(mix(c, hot, heat))))
        }
        wave(sea - 6, (0.38, 0.72, 0.94), (0.88, 0.42, 0.46), now * 0.8)
        let bob = f.dip + sin(now * 1.4) * 2.5 * (1 - f.alt), top = sea - 6 + bob, w = 290 - 120 * heat, cx = W / 2
        if top < H + 40 {
            var p = Path(); p.move(to: CGPoint(x: cx - w / 2, y: top)); p.addLine(to: CGPoint(x: cx + w / 2, y: top))
            p.addLine(to: CGPoint(x: cx + w / 2 - 24, y: top + 44)); p.addLine(to: CGPoint(x: cx + 14, y: top + 32))
            p.addLine(to: CGPoint(x: cx - 26, y: top + 52)); p.addLine(to: CGPoint(x: cx - w / 2 + 26, y: top + 36)); p.closeSubpath()
            g.fill(p, with: .color(ice)); g.fill(oval(cx, top, w, 34), with: .color(.white))
            g.fill(oval(cx, top + 2, 108 * (1 - clamp(-f.y / 300)), 13), with: .color(ice))
        }
        if f.lifted >= 0 {
            for i in 0..<14 {
                let side = Double(i % 7) / 6 * 2 - 1
                puff(g, CGPoint(x: cx + side * 150 * outCubic(f.lifted * 1.6), y: top - 6 - 20 * hash(i)), age: f.lifted / (0.8 + 0.4 * hash(i + 3)), seed: i, scale: 0.62)
            }
        }
        if !f.hidden {
            var o = f.pose; o.heat = flight.up ? 0 : heat
            o.blink = now.truncatingRemainder(dividingBy: 3.7) < 0.13
            if o.look == .zero { o.look = look }
            let hop = now - poke, air = hop < 0.5 && !flight.up ? sin(.pi * hop / 0.5) : 0
            o.flap += air * 70
            if hop >= 0.5, hop < 1.2, !flight.up { let q = exp(-7 * (hop - 0.5)) * cos(16 * (hop - 0.5)); o.sy -= 0.16 * q; o.sx += 0.1 * q }
            let y = flight.up ? mix(feet.y + bob * (1 - f.alt), H * 0.62, f.alt) : mix(feet.y + bob, H * 0.62, f.alt)
            drawPenguin(g, at: CGPoint(x: cx, y: y + f.y - 46 * air), pose: o, time: now)
        }
        wave(sea + 44, (0.16, 0.50, 0.84), (0.68, 0.24, 0.42), now * 1.1 + 2)
        if f.landed >= 0, f.landed < 1 {
            for i in 0..<22 {
                let t = f.landed, vx = (hash(i) - 0.5) * 460, vy = -180 - 260 * hash(i + 30), r = 4 + 9 * hash(i + 60)
                g.fill(oval(cx + (vx > 0 ? 1 : -1) * 90 + vx * t, sea + 20 + vy * t + 620 * t * t, r, r * 1.25), with: .color(rgb((0.72, 0.91, 1)).opacity(1 - t)))
            }
        }
        wave(sea + 92, (0.10, 0.36, 0.72), (0.50, 0.15, 0.36), now * 0.9 + 4)
    }
}

/// One lap around the whole screen: up out of the window, a dive, then off the top.
struct Lap {
    let from: CGPoint, size: CGSize               // `from` is the middle of the body
    static let flight = 1.75, total = 2.7
    func point(_ u: Double) -> CGPoint {
        let right = from.x < size.width / 2, end = CGPoint(x: size.width * (right ? 0.86 : 0.14), y: -320)
        let a = from, b = CGPoint(x: from.x + (right ? 60 : -60), y: -size.height * 0.62), c = CGPoint(x: size.width * (right ? 0.74 : 0.26), y: size.height * 2.05), v = 1 - u
        func f(_ p: Double, _ q: Double, _ r: Double, _ s: Double) -> Double { v * v * v * p + 3 * v * v * u * q + 3 * v * u * u * r + u * u * u * s }
        return CGPoint(x: f(a.x, b.x, c.x, end.x), y: f(a.y, b.y, c.y, end.y))
    }
    func u(_ t: Double) -> Double { let x = clamp(t / Self.flight); return x * x * (1.6 - 0.6 * x) }
    func draw(_ g: GraphicsContext, _ t: Double) {
        func heading(_ n: Double) -> Double {
            let p = point(n), q = point(min(1, n + 0.004)); let a = atan2(q.y - p.y, q.x - p.x) + .pi / 2
            return a > .pi ? a - 2 * .pi : a
        }
        for i in 0..<Int(min(t, Self.flight) / 0.016) {
            let born = Double(i) * 0.016, n = u(born), p = point(n), a = heading(n), d = 95 * (1 + 0.35 * sin(.pi * n))
            puff(g, CGPoint(x: p.x - sin(a) * d, y: p.y + cos(a) * d), age: (t - born) / 0.85, seed: i, scale: 0.75)
        }
        guard t < Self.flight else { return }
        let n = u(t), p = point(n), kick = smooth(t / 0.25), size = 1 + 0.35 * sin(.pi * n)
        var o = Pose(); o.rot = heading(n) * kick; o.flame = 1.25; o.flap = 6; o.wind = 1; o.goggles = 1
        o.sy = 1 + 0.16 * kick; o.sx = 1 - 0.1 * kick
        drawPenguin(g, at: CGPoint(x: p.x, y: p.y + 90 * size), scale: size, pose: o, time: t)
    }
}
