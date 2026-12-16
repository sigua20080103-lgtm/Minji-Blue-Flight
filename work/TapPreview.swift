import Foundation
import CoreGraphics

// 360 × 206 logical points. Mouse coordinates start at the lower left.
private let tapScreen = CGRect(x: 0, y: 0, width: 360, height: 206)
private let tapSize = 96.0
private let interval = 144       // hundredths of a second per interaction
private let cycle = interval * 5

private struct TapShot {
    let frame: FlightFrame
    let cursor: CGPoint
    let phase: Double
    let local: Int
}

private func tapSequence() -> [TapShot] {
    // The third and fourth targets place the tip near the lower edge.
    let targets = [
        CGPoint(x: 82, y: 177), CGPoint(x: 285, y: 145),
        CGPoint(x: 235, y: 34), CGPoint(x: 65, y: 59),
        CGPoint(x: 279, y: 176)
    ]
    let bends = [
        CGPoint(x: 0, y: 10), CGPoint(x: 14, y: -5),
        CGPoint(x: -4, y: -13), CGPoint(x: -10, y: 12),
        CGPoint(x: 0, y: 9)
    ]
    var motion = Motion()
    var director = PlayDirector()
    var shots: [TapShot] = []
    // Pre-roll one breathing cycle so the spring already carries the return
    // flight's momentum at the cut. Only the visible pass receives clicks.
    for tick in -240..<cycle {
        let clock = Double(tick + 240) / 100
        let beat = (tick + cycle - 8) % cycle
        let index = beat / interval
        let local = beat % interval
        let a = targets[index], b = targets[(index + 1) % targets.count]
        let bend = bends[index]
        let u = smooth(Double(local - 92) / 52)
        let arc = 4 * u * (1 - u)
        let point = CGPoint(x: a.x + (b.x - a.x) * u + bend.x * arc,
                            y: a.y + (b.y - a.y) * u + bend.y * arc)
        let down = tick >= 0 && (8..<16).contains(local)
        let hold = director.holdsOrientation(at: point, down: down)
        motion.step(point, area: tapScreen, size: tapSize, at: clock,
                    down: down, hide: false, hold: hold)
        let frame = director.sample(t: clock, cursor: point, area: tapScreen,
                                    size: tapSize, motion: &motion, down: down,
                                    enabled: false, hide: false)
        if tick >= 0 && tick % 4 == 0 {
            shots.append(TapShot(frame: frame, cursor: point,
                                 phase: tau * Double(tick) / Double(cycle), local: local))
        }
    }
    return shots
}

private extension Pen {
    func tapSky(_ phase: Double) {
        let sky = CGGradient(colorsSpace: rgb,
            colors: [color(0x7CABFF), color(0xACD6FF), color(0xE9F9FF)] as CFArray,
            locations: [0, 0.55, 1])!
        c.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 50, y: 412),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        let drift = 11 * sin(phase)
        let specks: [(Double,Double,Double)] = [
            (63, 117, 9), (96, 83, 3), (210, 32, 2), (324, 60, 6),
            (389, 122, 2), (490, 44, 4), (650, 78, 10), (670, 115, 3),
            (574, 202, 6), (105, 206, 3), (22, 186, 2), (348, 310, 7),
            (480, 278, 3), (611, 257, 4), (241, 265, 2), (280, 129, 3)
        ]
        for (i, s) in specks.enumerated() {
            let k = Double(i) * 1.71
            let pulse = 0.5 + 0.5 * sin(phase * 3 + k)
            scoped(s.0 + drift * 0.39, s.1 + 3 * cos(k + phase)) {
                c.setAlpha(0.48 + 0.46 * pulse)
                if s.2 > 4 { star(0, 0, s.2 * (0.78 + 0.31 * pulse), white, 0.14) }
                else { dot(0, 0, s.2, white) }
            }
        }
        func cloud(_ x: Double, _ y: Double, _ scale: Double, _ shade: Int) {
            scoped(x, y, 0, scale, scale) {
                let cloud = p(-209, 218, [-209, 66], [-203, 13, -154, 2, -122, 16],
                              [-111, -24, -82, -37, -51, -29],
                              [-31, -92, 65, -89, 78, -24],
                              [131, -46, 162, 0, 159, 26],
                              [211, 18, 235, 57, 232, 89], [232, 218])
                draw(cloud, shade)
            }
        }
        cloud(25 + drift, 288, 1.01, 0xE1F3FF)
        cloud(680 + drift, 296, 1.19, 0xE1F3FF)
        cloud(292 + drift, 398, 1.4, 0xE1F3FF)
        cloud(1 - drift, 338, 1.12, white)
        cloud(685 - drift, 344, 1.14, white)
        cloud(213 - drift, 418, 1.2, white)
        cloud(470 - drift, 416, 1.31, white)
        cloud(2 + drift * 0.65, 417, 1.16, 0xD4E8FF)
        cloud(722 + drift * 0.65, 421, 1.22, 0xD4E8FF)
        star(59 - drift, 285 + 4 * cos(phase), 11, 0xFF93BE, -0.17)
        star(650 - drift, 298 - 4 * cos(phase), 13, 0x73B5FF, 0.12)
    }

    func tapPointer(_ local: Int) {
        let elapsed = Double(local - 16) / 100
        if elapsed >= 0 && elapsed < 0.38 {
            let u = elapsed / 0.38
            let r = 10 + 38 * (1 - pow(1 - u, 2))
            scoped {
                c.setAlpha(0.72 * (1 - smooth(u)))
                draw(oval(0, 0, r, r), nil, 5.3, 0x6EACFF)
                draw(oval(0, 0, r, r), nil, 3.3, white)
            }
        }
        let press = smooth(Double(local - 6) / 6) * (1 - smooth(elapsed / 0.09))
        let scale = 2.24 * (1 - 0.16 * press)
        scoped(0, 0, 0, scale, scale) {
            c.setShadow(offset: CGSize(width: 0.8, height: -2), blur: 3.5,
                        color: color(0x153C87, 0.42))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            scoped(-1.65, -1.55) { arrow() }
            c.endTransparencyLayer()
        }
    }
}

private func tapImage(_ shot: TapShot) -> CGImage {
    render(720, 412) { c in
        let d = Pen(c: c)
        d.tapSky(shot.phase)
        let centre = shot.frame.centre
        let scale = 2 * tapSize / 272
        d.scoped(2 * centre.x - tapSize, 412 - 2 * centre.y - tapSize, 0, scale, scale) {
            c.setShadow(offset: CGSize(width: 1, height: -5), blur: 7,
                        color: color(0x254B9A, 0.25))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            d.companion(shot.frame.pose)
            c.endTransparencyLayer()
        }
        d.scoped(2 * shot.cursor.x, 412 - 2 * shot.cursor.y) { d.tapPointer(shot.local) }
    }
}

@main struct TapPreview {
    static func main() throws {
        let dir = URL(fileURLWithPath: "work/tap-frames", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let shots = tapSequence()
        DispatchQueue.concurrentPerform(iterations: shots.count) { i in
            autoreleasepool {
                let target = dir.appendingPathComponent(String(format: "%03d.png", i))
                png(tapImage(shots[i]), target)
            }
        }
    }
}
