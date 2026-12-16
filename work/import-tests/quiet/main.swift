import Foundation
import CoreGraphics

// Standalone with Art.swift, Motion.swift and Play.swift. Use simulated time;
// no input events or timers are installed.
let display = CGRect(x:0,y:0,width:1512,height:982)
let origin = CGPoint(x:730,y:520)
var failures = 0
var longDelays = [Double](), shortDelays = [Double]()
var totalFrames = 0
struct QuietTest {
    let hz: Int
    let name: String
    var m = Motion()
    var d = PlayDirector()
    var cursor = origin
    var counter: UInt32 = 237
    var index = 0
    var accepted = 0
    var lastClick = -1.0
    var lastFrameOnStage = false
    var now: Double { Double(index)/Double(hz) }
    var dt: Double { 1.0/Double(hz) }
    func expect(_ ok: Bool, _ reason: String) {
        if !ok {
            failures += 1
            if failures<=24 { print("FAIL",name,hz,"Hz",reason,"frame",index,"attempts",d.attempts) }
        }
    }
    mutating func tick(_ down: Bool = false) {
        let t = now
        let hold = d.holdsOrientation(at:cursor,down:down)
        m.step(cursor,area:display,size:58,at:t,down:down,hide:false,
               hold:hold,left:down,leftCount:counter)
        let f = d.sample(t:t,cursor:cursor,area:display,size:58,motion:&m,
                         down:down,enabled:true,hide:false)
        lastFrameOnStage = f.onStage
        if m.sinceClick==0 { accepted+=1; lastClick=t }
        totalFrames+=1
        index+=1
    }
    mutating func wait(_ seconds: Double) {
        let count = Int((seconds*Double(hz)).rounded())
        for _ in 0..<count { tick() }
    }
    // The hardware counter rises *on press*. A same-frame tap must be counted
    // once even when no tick samples the button in the down state.
    mutating func click(trackpad: Bool = false) {
        let before=accepted
        counter &+= 1
        if !trackpad {
            for _ in 0..<max(1,hz/20) { tick(true) }
            expect(accepted==before,"left-down triggered click before release")
        }
        tick()
        expect(accepted==before+1 && m.sinceClick==0,"left click not detected exactly once")
    }
    mutating func nextShow(after start:Double, prior:Int, short:Bool=false) {
        let clicks=accepted
        let limit = short ? 1.4:15.2
        var began = -1.0
        while now-start<=limit {
            let t=now
            tick()
            if d.attempts>prior {
                began=t-start
                expect(lastFrameOnStage,"attempt recorded without a show")
                break
            }
        }
        expect(accepted==clicks,"duplicate synthetic tap")
        expect(d.attempts==prior+1 && began>=0,"no new idle show before deadline")
        if began<0 {return}
        if short {
            shortDelays.append(began)
            expect(began>=0.90-1e-6 && began<=1.20+dt+1e-6,
                   "expected 0.90–1.20 s after movement, saw \(began)")
        } else {
            let delay=began-0.74
            longDelays.append(delay)
            expect(delay>=8.0-1e-6 && delay<=14.0+2*dt+1e-6,
                   "expected 8–14 s after click animation, saw \(delay)")
        }
    }
    mutating func quiet(_ prior: Int = 0) {
        expect(d.attempts==prior,"show triggered before quiet interval elapsed")
        let clickTime=lastClick
        nextShow(after:clickTime,prior:prior)
    }
}

for hz in [30,60,120] {
    for _ in 0..<4 {
        for tap in [false,true] {
            var one=QuietTest(hz:hz,name:tap ? "between frames":"stationary click")
            one.wait(0.23)
            one.click(trackpad:tap)
            one.wait(0.42)
            one.expect(one.m.sinceClick>0 && !one.lastFrameOnStage,"short action missing or masked")
            one.wait(0.45)
            one.expect(one.m.sinceClick<0,"short action failed to finish")
            one.quiet()

            var interrupted=QuietTest(hz:hz,name:tap ? "tap interrupts":"click interrupts")
            interrupted.wait(1.40)
            interrupted.expect(interrupted.d.attempts==1 && interrupted.lastFrameOnStage,
                               "opening idle show missing")
            interrupted.click(trackpad:tap)
            interrupted.wait(0.50)
            interrupted.expect(!interrupted.lastFrameOnStage,"interrupted show did not clear")
            interrupted.quiet(1)
        }
        var repeatClick=QuietTest(hz:hz,name:"click train and later refresh")
        repeatClick.wait(0.20)
        repeatClick.click()
        repeatClick.wait(0.14)
        repeatClick.click(trackpad:true)
        repeatClick.wait(0.28)
        repeatClick.click()
        repeatClick.wait(7.45)
        repeatClick.expect(repeatClick.d.attempts==0,"idle started before final click")
        repeatClick.click(trackpad:true)
        repeatClick.expect(repeatClick.accepted==4,"click train count")
        repeatClick.quiet()

        var jitter=QuietTest(hz:hz,name:"jitter within 4 pt")
        jitter.wait(0.20)
        jitter.click()
        for i in 0..<(hz*3) {
            let delta = i.isMultiple(of:2) ? 0.45 : -0.45
            jitter.cursor=CGPoint(x:origin.x+delta,y:origin.y)
            jitter.tick()
        }
        jitter.cursor=CGPoint(x:origin.x+4,y:origin.y)
        jitter.tick()
        jitter.quiet()

        for elapsed in [0.21,2.0] {
            var moved=QuietTest(hz:hz,name:"intentional displacement after \(elapsed)s")
            moved.wait(0.22)
            moved.click()
            moved.wait(elapsed)
            moved.expect(moved.d.attempts==0,"show triggered before movement")
            moved.cursor=CGPoint(x:origin.x+5,y:origin.y)
            let stopped=moved.now
            moved.nextShow(after:stopped,prior:0,short:true)
        }
    }
}
func rangeOf(_ values:[Double])->String {
    String(format:"%.3f–%.3f s",values.min() ?? -1.0,values.max() ?? -1.0)
}
print("Quiet tests",totalFrames,"frames,",longDelays.count,"post-action waits",rangeOf(longDelays),
      shortDelays.count,"post-move waits",rangeOf(shortDelays),"failures",failures)
if failures>0 {exit(1)}
print("PASS stationary, repeated, missed-frame taps, interrupted idle, wobble and deliberate motion")
