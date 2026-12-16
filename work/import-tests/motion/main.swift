import Foundation
import CoreGraphics

// Compile from the project root with
// swiftc -module-cache-path work/swiftcache work/Art.swift work/Motion.swift work/import-tests/motion/main.swift -o work/import-tests/motion/check
let displays = [
    CGRect(x:0, y:0, width:1512, height:982),
    CGRect(x:-2560, y:-180, width:2560, height:1440),
    CGRect(x:30, y:982, width:1920, height:1080),
    CGRect(x:20, y:-1200, width:1920, height:1200)
]
let sizes = [42.0, 58, 78, 104]
let base = displays[0]
let home = CGPoint(x:570,y:520)
func pt(_ x:Double, _ y:Double) -> CGPoint { .init(x:x,y:y) }
func dist(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x-b.x,a.y-b.y) }
func fmt(_ x:Double) -> String { String(format:"%.3f",x) }
var failures: [String:Int] = [:]
var samples = 0, minGap = Double.infinity
var smallest: [String:Double] = [:]

func check(_ yes: Bool, _ label: String, _ details: @autoclosure () -> String = "") {
    guard !yes else { return }
    if failures[label] == nil { print("FAIL",label,details()) }
    failures[label,default:0] += 1
}
struct Run {
    var state = Motion()
    var time = 0.0
    var area = base
    var size = 58.0
    var dt = 1.0/60.0
    var down = false
    var hide = false
    var label = "normal"
    var location = home
    var rect: CGRect {
        let h = size/2
        return CGRect(x:round(state.centre.x-h), y:round(state.centre.y-h),width:size,height:size)
    }
    mutating func step(_ c: CGPoint, count:Int = 1) {
        for _ in 0..<count {
            state.step(c, area:area, size:size, at:time, down:down, hide:hide)
            let tile = rect
            let gap = hypot(max(0,abs(tile.midX-c.x)-size/2),max(0,abs(tile.midY-c.y)-size/2))
            minGap = min(gap,minGap)
            // During a crossing the pointer is beside the tile.
            check(gap>=3.49, "insufficient clearance \(label)", "size=\(size) t=\(time) gap=\(gap) prev=\(location) c=\(c) tile=\(tile)")
            smallest[label] = min(gap,smallest[label] ?? .infinity)
            check(area.contains(tile), "off-screen \(label)", "screen=\(area) sample=\(samples) tile=\(tile) c=\(c)")
            check(!tile.contains(c), "cursor overlap \(label)", "size=\(size) sample=\(samples) t=\(time) tile=\(tile) c=\(c) prev=\(location)")
            check((-1.0001...1.0001).contains(state.turn), "invalid turn")
            check((0...1).contains(state.opacity), "invalid opacity")
            check((0...1).contains(state.flight), "invalid speed")
            if !hide { check(state.visible, "hidden while disabled") }
            samples+=1
            time+=dt
            location=c
        }
    }
}
func testClicksAndHide() {
    var r = Run(hide:true,label:"idle")
    r.step(home,count:180)
    check(r.state.opacity > 0.999 && r.state.visible, "hidden before three seconds")
    r.step(home,count:10)
    check(r.state.visible && r.state.opacity > 0 && r.state.opacity < 1, "missing fade")
    r.step(home,count:16)
    check(!r.state.visible && r.state.opacity == 0, "idle never hides")
    r.down=true
    r.step(home)
    check(r.state.visible && r.state.opacity > 0.999 && r.state.sinceClick<0,"press must wake without triggering a tap")
    r.step(home,count:240)
    check(r.state.sinceClick < 0 && r.state.visible, "click retriggered during hold or hidden")
    r.down=false
    r.step(home)
    r.down=true
    r.step(home)
    r.down=false
    r.step(home)
    check(r.state.sinceClick == 0,"second click ignored")
    r.step(home,count:240)
    r.step(pt(580,510))
    check(r.state.visible && r.state.opacity > 0.999,"movement fails to wake")
    r.hide=false
    r.step(home,count:240)
}
func testInertia() {
    // A sudden 60 pt step followed by a long dwell. Measure the first-frame lag and convergence.
    for fps in [30.0,60.0,120.0] {
        var r = Run(dt:1/fps,label:"step")
        r.step(home,count:Int(fps/2))
        let before=r.state.centre
        r.step(pt(home.x+60,home.y))
        let first = r.state.centre
        let t1 = first.x-before.x
        var trace=[first]
        for _ in 1...Int(fps*2) {
            r.step(pt(home.x+60,home.y))
            trace.append(r.state.centre)
        }
        let end=trace.last!
        let gap = dist(first,end)
        let rem = dist(trace[Int(fps)],end)
        let tail = trace.suffix(Int(fps/2)).map { dist($0,end) }.max()!
        let lag = trace.lastIndex(where:{ dist($0,end) > 1.0 }) ?? -1
        print("Step",Int(fps),"fps first ∆x",fmt(t1),"remaining",fmt(gap),"settle ±1pt",fmt(Double(lag+1)/fps),"s drift after 1s",fmt(rem))
        check(gap>0.75,"no inertia","fps=\(fps) first=\(first), end=\(end)")
        check(dist(first,trace[Int(fps/5)])>0.5,"no movement after stop")
        check(rem<1 && tail<0.2,"persistent oscillation")
        check(r.state.flight<0.01,"speed never returns to rest")
    }
}
func testTurns() {
    for fps in [30.0,60.0,120.0] {
        for hold in [false,true] {
            var r = Run(dt:1/fps,label:hold ? "drag":"move")
            r.step(home)
            r.down = hold
            var changes=0
            var intermediateTurns=0
            for right in [true,false,true,false] {
                let sign:Double = right ? 1:-1
                let start = r.location
                var latency = -1.0
                for i in 1...Int(fps*0.7) {
                    let prev=r.state.facingRight
                    r.step(pt(start.x+sign*640*Double(i)/fps,start.y))
                    if r.state.facingRight != prev { changes += 1 }
                    if abs(r.state.turn) < 0.9 { intermediateTurns+=1 }
                    if r.state.facingRight == right && latency<0 { latency=Double(i)/fps }
                }
                check(latency>0 && latency<0.30, "slow or absent turn (\(r.label))", "right=\(right) fps=\(fps) latency=\(latency)")
                check(r.state.facingRight == right && sign*r.state.turn>0.80,"inconsistent turn","turn=\(r.state.turn)")
                check(r.state.flight>0.6, "weak flight signal")
                let p=r.location
                // Vary subpoint horizontal input with a vertical sweep, then stop.
                for i in 0..<Int(fps*0.6) {
                    let j = i.isMultiple(of:2) ? 0.5:-0.5
                    r.step(pt(p.x+j,p.y+sign*200*Double(i)/fps))
                    check(r.state.facingRight==right, "vertical/jitter flipped direction", "i=\(i) fps=\(fps) right=\(right)")
                }
                r.step(p,count:Int(fps*0.50))
                check(r.state.facingRight==right, "stop flipped direction","fps=\(fps) right=\(right)")
            }
            check((3...4).contains(changes),"wrong direction change count","changes=\(changes)")
            check(intermediateTurns>1, "instantaneous turn")
            print("Direction",Int(fps),"fps",r.label,"turns",changes,"intermediate frames",intermediateTurns)
        }
    }
}
func testScreens() {
    for size in sizes {
        var r=Run(size:size,label:"screen")
        for frame in displays + [base] {
            r.area=frame
            let corners=[pt(frame.minX,frame.maxY),pt(frame.maxX-0.5,frame.maxY),pt(frame.maxX-0.5,frame.minY+0.5),pt(frame.minX,frame.minY+0.5)]
            r.step(pt(frame.midX,frame.midY))
            check(dist(r.state.centre,r.location)<size*1.7,"screen transition not reset","\(frame) → \(r.state.centre)")
            for c in corners {
                r.step(c,count:80)
                check(dist(r.state.centre,r.location)<size*1.7,"too far at corner")
            }
            r.time+=1.5
            r.step(pt(frame.midX,frame.midY))
            check(dist(r.state.centre,r.location)<size*1.7,"pause reset failed")
        }
    }
}
func testPaths(){
    for size in sizes {
        for fps in [30.0,60.0,120.0] {
            var r = Run(size:size,dt:1/fps,label:"circle")
            for i in 0..<Int(fps*4) {
                let u=Double(i)/fps*3.6
                r.step(pt(730+310*cos(u),521+260*sin(u)))
            }
            r.label="diagonal"
            for i in 0...Int(fps/2) {
                let u=Double(i)/fps*2
                r.step(pt(240+860*u,916-860*u))
            }
            r.label="perimeter"
            for pass in 0...1 {
                r.down = pass == 1
                for (a,b) in [(pt(1,1),pt(1511,1)),(pt(1511,1),pt(1511,981)),(pt(1511,981),pt(1,981)),(pt(1,981),pt(1,1))] {
                    let n=Int(fps*dist(a,b)/750)
                    for i in 0...n {
                        let u=Double(i)/Double(n)
                        r.step(pt(a.x+(b.x-a.x)*u,a.y+(b.y-a.y)*u))
                    }
                }
            }
        }
    }
}
func testFineTurns() {
    for down in [true,false] {
        for distance in [0.5, 1.0, 2.0] {
            var r = Run(down:down,label:"fine")
            r.step(home)
            r.step(pt(home.x-36,home.y),count:18)
            var positions:[Double]=[], times:[Double]=[]
            for right in [true,false,true,false] {
                let sign:Double = right ? 1:-1
                let start = r.location
                // Reversing tiny motions should not count as intentional travel.
                for i in 0..<60 {
                    let j = [0.5,1.0,0.5,0.0][i%4]
                    r.step(pt(start.x+j*sign,start.y))
                    check(r.state.facingRight != right, "micro-jitter flipped direction")
                }
                var travel = 0.0
                var startTurn = 0.0
                var timeToSettle = 0.0
                for i in 1...36 {
                    let moved = min(16,Double(i)*distance)
                    r.step(pt(start.x+sign*moved,start.y))
                    if r.state.facingRight == right && travel == 0 {
                        travel=moved
                        startTurn = r.time
                    }
                    if r.state.turn*sign>0.94 && travel>0 && timeToSettle==0 {
                        timeToSettle = r.time-startTurn+1e-7
                    }
                }
                check(travel >= 2 && travel<=8,"fine movement threshold","step=\(distance) change after \(travel) pt")
                check(timeToSettle>0 && timeToSettle<0.21,"turn never settles","latency=\(timeToSettle) t=\(r.time)")
                positions.append(travel)
                times.append(timeToSettle)
                r.step(r.location,count:18)
            }
            print("Fine",down ? "drag":"move",distance,"pt/frame threshold",positions.map(fmt).joined(separator:","),"settle",times.map(fmt).joined(separator:","))
        }
    }
}
testClicksAndHide()
testFineTurns()
testInertia()
testTurns()
testScreens()
testPaths()
print("Samples",samples,"minimum pointer gap (pt)",fmt(minGap))
for k in smallest.keys.sorted() {print("  ",k,fmt(smallest[k]!))}
if !failures.isEmpty {
    for k in failures.keys.sorted(){ print("  ",k,failures[k]!) }
    exit(1)
}
print("PASS")
