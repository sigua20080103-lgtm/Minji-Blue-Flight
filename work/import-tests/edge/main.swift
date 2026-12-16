import Foundation
import CoreGraphics

// A switch spans twice the resting vertical offset. Test its motion relative
// to the pointer, so a moving pointer cannot conceal an abrupt side change.
struct EdgeStats {
    var samples = 0
    var worstJump = 0.0, worstSpeed = 0.0, worstFraction = 0.0
    var worstRest = 0.0, worstRestDrift = 0.0
    var minClearance = Double.infinity, minRadius = Double.infinity
    var covered = 0, switches = 0, failed = 0
    var worstLocation = ""
    mutating func merge(_ other: EdgeStats) {
        samples += other.samples
        switches += other.switches
        covered += other.covered
        failed += other.failed
        if other.worstSpeed > worstSpeed { worstLocation = other.worstLocation }
        worstSpeed = max(worstSpeed, other.worstSpeed)
        worstJump = max(worstJump, other.worstJump)
        worstFraction = max(worstFraction, other.worstFraction)
        worstRest = max(worstRest, other.worstRest)
        worstRestDrift = max(worstRestDrift, other.worstRestDrift)
        minClearance = min(minClearance, other.minClearance)
        minRadius = min(minRadius, other.minRadius)
    }
    func report(_ label: String) {
        let numbers = [worstJump, 100*worstFraction, worstSpeed, minClearance, minRadius, worstRest, worstRestDrift]
        let values = numbers.map { String(format:"%.3f",$0) }.joined(separator:"  ")
        print("\(label) samples=\(samples) changes=\(switches) overlap=\(covered) failures=\(failed) | \(values) | \(worstLocation)")
    }
}

struct EdgeRun {
    let name: String
    let size: Double
    let hz: Double
    let area: CGRect
    var state = Motion()
    var stats = EdgeStats()
    var previous: CGPoint?
    var cursor = CGPoint.zero
    var side = 0
    var stepNumber = 0
    var problems = Set<String>()
    var restY: Double { size/2 + 14 }
    var description: String { "\(name) \(Int(size))pt \(Int(hz))Hz" }
    mutating func fail(_ reason: String) {
        if problems.insert(reason).inserted {
            stats.failed += 1
            print("FAIL",description,reason,"sample",stepNumber,"cursor",cursor,"centre",state.centre)
        }
    }
    // Input coordinates are relative to each display, including a negative origin.
    mutating func tick(_ x: Double, _ y: Double, down: Bool = false) {
        cursor = CGPoint(x:area.minX+x, y:area.minY+y)
        state.step(cursor, area:area, size:size, at:Double(stepNumber)/hz, down:down, hide:false)
        let p = state.centre, h = size/2
        let delta = CGPoint(x:p.x - cursor.x, y:p.y - cursor.y)
        if let prev = previous {
            let jump = hypot(delta.x - prev.x, delta.y - prev.y)
            let fraction = jump / (2*restY)
            let speed = fraction * hz
            if speed > stats.worstSpeed {
                stats.worstLocation = "\(description) #\(stepNumber) y=\(String(format:"%.2f",y))"
            }
            stats.worstJump = max(stats.worstJump,jump)
            stats.worstFraction = max(stats.worstFraction,fraction)
            stats.worstSpeed = max(stats.worstSpeed,speed)
            if fraction > 0.48 || speed > 16 { fail("discontinuous switch") }
        }
        // Keep the tile on screen and inspect its rounded panel geometry too.
        let tile = CGRect(x:round(p.x-h),y:round(p.y-h),width:size,height:size)
        if !p.x.isFinite || !p.y.isFinite || !area.contains(tile) { fail("escaped display") }
        let gapX = abs(tile.midX-cursor.x)-h
        let gapY = abs(tile.midY-cursor.y)-h
        let clearance = hypot(max(0,gapX),max(0,gapY))
        stats.minClearance = min(stats.minClearance,clearance)
        stats.minRadius = min(stats.minRadius,hypot(delta.x,delta.y))
        if tile.contains(cursor) { stats.covered += 1; fail("covered hotspot") }
        // Count completed transitions, ignoring subpixel movement across y=0.
        let sign = delta.y > 1 ? 1 : (delta.y < -1 ? -1 : 0)
        if sign != 0 {
            if side != 0 && side != sign { stats.switches += 1 }
            side = sign
        }
        previous = delta
        stats.samples += 1
        stepNumber += 1
    }
    mutating func glide(_ x: Double, _ y: Double, speed: Double, down: Bool = false) {
        let x0 = cursor.x-area.minX, y0 = cursor.y-area.minY
        let count = max(1, Int(ceil(hypot(x-x0,y-y0)*hz/speed)))
        for i in 1...count {
            let r = Double(i)/Double(count)
            tick(x0+(x-x0)*r,y0+(y-y0)*r,down:down)
        }
    }
    mutating func settle(above: Bool) {
        let x = cursor.x-area.minX, y = cursor.y-area.minY
        let count = Int(hz.rounded())
        for _ in 0..<count { tick(x,y) }
        let anchor = state.centre
        for _ in 0..<max(2,count/4) {
            tick(x,y)
            let drift = hypot(state.centre.x-anchor.x,state.centre.y-anchor.y)
            stats.worstRestDrift = max(stats.worstRestDrift,drift)
            if drift>0.15 { fail("continued drifting after rest") }
        }
        let targetY = cursor.y + (above ? restY : -restY)
        let error = abs(state.centre.y - targetY)
        stats.worstRest = max(stats.worstRest,error)
        if error > 0.5 { fail("incorrect final offset") }
        if abs(state.centre.x - cursor.x) > 1.5*size+10 { fail("stranded horizontally") }
    }
}

let displays = [CGRect(x:0,y:0,width:1512,height:982), CGRect(x:-1920,y:-280,width:1920,height:1080)]
var total = EdgeStats()
print("max relative step (pt) | max switch (%) | max spans/s | min rounded gap (pt) | min centre radius (pt) | max rest error (pt) | tail drift (pt)")
for hz in [30.0,60.0,120.0] {
    for size in [42.0,58.0,78.0,104.0] {
        var group = EdgeStats()
        let high = 2*size+50, low = 0.5
        for frame in displays {
            let mid = frame.width/2
            for (index,x) in [0.0,mid,frame.width-0.5].enumerated() {
                // Slow vertical descent, complete stop at the edge and return.
                var r = EdgeRun(name:"slow-\(index)",size:size,hz:hz,area:frame)
                r.tick(x,high)
                r.glide(x,low,speed:48)
                r.settle(above:true)
                if r.stats.switches != 1 { r.fail("chatter on descent") }
                r.glide(x,high,speed:82)
                r.settle(above:false)
                if r.stats.switches != 2 { r.fail("chatter on ascent") }
                group.merge(r.stats)

                // Stop immediately after crossing each threshold. Time, not
                // another pointer event, must carry the sprite to the other side.
                var hold = EdgeRun(name:"stop-\(index)",size:size,hz:hz,area:frame)
                hold.tick(x,size+20)
                hold.glide(x,size+9,speed:102)
                hold.settle(above:true)
                hold.glide(x,1.58*size+20,speed:125)
                hold.settle(above:false)
                if hold.stats.switches != 2 { hold.fail("incomplete stationary switch") }
                group.merge(hold.stats)

                // Reverse before the first switch has time to finish.
                var rev = EdgeRun(name:"reverse-\(index)",size:size,hz:hz,area:frame)
                rev.tick(x,size+23)
                rev.glide(x,size+10,speed:190,down:true)
                rev.glide(x,high,speed:440,down:true)
                rev.settle(above:false)
                rev.glide(x,low,speed:300,down:true)
                rev.settle(above:true)
                group.merge(rev.stats)
            }
            for (index,x) in [0.0,frame.width-0.5].enumerated() {
                let start = index==0 ? size+64 : frame.width-size-64
                var r = EdgeRun(name:"diagonal-\(index)",size:size,hz:hz,area:frame)
                r.tick(start,high)
                r.glide(x,low,speed:146)
                r.settle(above:true)
                r.glide(start,high,speed:205)
                r.settle(above:false)
                if r.stats.switches != 2 { r.fail("corner switch count") }
                group.merge(r.stats)
            }
        }
        group.report("\(Int(hz))Hz \(Int(size))pt")
        total.merge(group)
    }
}
total.report("TOTAL")
if total.failed>0 { exit(1) }
print("PASS edge continuity, settling, reversals and corners")
