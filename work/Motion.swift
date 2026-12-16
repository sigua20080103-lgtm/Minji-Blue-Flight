import Foundation
import CoreGraphics

// Screen-space spring. Units are points and seconds. A small dead band on
// horizontal travel keeps a slight tremor or a vertical drag from flipping her.
struct Motion {
    private(set) var centre:CGPoint = .zero
    private(set) var visible = true
    private(set) var opacity = 1.0
    private(set) var sinceClick = -1.0
    private(set) var flight = 0.0
    private(set) var gaze = -0.65
    private(set) var facingRight = false
    private(set) var turn = -1.0
    private(set) var idle = 0.0
    private(set) var velocity = CGPoint.zero
    private var last = CGPoint.zero
    private var lastTime = -1.0
    private var lastAction = -1.0
    private(set) var tap:Tap = .heart
    private var bag = [Tap]()
    private var lastHit = -10.0
    private var pressTime:Double?
    private var hitPosition = CGPoint.zero
    private var pressed = false
    private var leftDownCount:UInt32?
    private var above = false
    // Track the pointer separately from the flight around it. The safety
    // margins can then move along the same curve as the displayed tile.
    private var anchor = CGPoint.zero
    private var phase = 0.0
    private var rate = 0.0
    private var easingX=false
    private var route = 1.0
    private var activeScreen = CGRect.zero
    private var offset = 0.0
    private var travel = 0.0
    private var idlePoint = CGPoint.zero
    // Let the last natural flight direction persist until the mouse changes it.
    mutating func land(facing direction:Double) {
        facingRight=direction>0
        turn=facingRight ? 1 : -1
        travel=0
    }
    private mutating func advanceTap() {
        if bag.isEmpty {
            bag=Tap.allCases.shuffled()
            if bag.last==tap {bag.swapAt(0,bag.count-1)}
        }
        tap=bag.removeLast()
    }
    mutating func step(_ cursor: CGPoint, area:CGRect, size:Double, at t:Double, down:Bool, hide:Bool, hold:Bool=false, left:Bool?=nil, leftCount:UInt32?=nil) {
        let reset = lastTime<0 || t-lastTime>0.35 || activeScreen != area
        let dt=min(0.08,max(0.001,t-lastTime))
        let h=size*0.5, gap=h+10
        if reset {
            last=cursor; lastAction=t; idlePoint=cursor; lastHit = -10
            velocity = .zero; activeScreen=area; above=false; flight=0
            pressTime=nil; rate=0; easingX=false
            travel=0; facingRight=cursor.x > area.maxX-size-10
            turn=facingRight ? 1 : -1; offset = -turn*gap
        }
        let dx=cursor.x-last.x,dy=cursor.y-last.y
        let distance=hypot(dx,dy)
        // Confirm a short left click on release. A drag stays a drag even
        // if the pointer returns to its original position before release.
        let primary=left ?? down
        // Trackpad taps can begin and end in the same display interval.
        // Only consult the left-down count for an otherwise missed click.
        if !reset && !pressed && !down && distance<=5 && t-lastTime<0.09,
           let old=leftDownCount, let count=leftCount, count != old {
            advanceTap(); lastHit=t
        }
        leftDownCount=leftCount
        if down && !pressed && primary && !reset {pressTime=t;hitPosition=cursor}
        if let start=pressTime {
            if hypot(cursor.x-hitPosition.x,cursor.y-hitPosition.y)>5 || t-start>0.45 || (down && !primary) {
                pressTime=nil
            } else if !down {
                advanceTap(); lastHit=t; pressTime=nil
            }
        }
        pressed=down
        sinceClick = t-lastHit<Tap.duration ? t-lastHit : -1
        if down || sinceClick==0 || hypot(cursor.x-idlePoint.x,cursor.y-idlePoint.y)>1.6 {
            lastAction=t; idlePoint=cursor
        }
        idle=t-lastAction
        if idle>0.18 {travel=0}
        if !hold && abs(dx)>abs(dy)*0.12 {
            travel = facingRight ? min(0,travel+dx) : max(0,travel+dx)
            if abs(travel)>=4.5 {facingRight=travel>0; travel=0}
        }
        let sign:Double=facingRight ? 1 : -1
        turn += max(-dt*17,min(dt*17,sign-turn))
        // Slide behind the tip with distance travelled, so reversing never
        // teleports across the pointer or makes the character fly backwards.
        offset=max(-gap,min(gap,offset-0.50*dx))
        if cursor.y<area.minY+size+11 {above=true}
        else if !hold && (reset || dy != 0) {
            // Begin a fast approach slightly earlier, inside the hysteresis band.
            let lead=min(0.49*size,max(0,-dy/dt)*0.10)
            if cursor.y<area.minY+size+16+lead {above=true}
            else if cursor.y>area.minY+1.58*size+16 {above=false}
        }
        let px = cursor.x+offset, py=cursor.y
        if reset {
            anchor=CGPoint(x:px,y:py)
            phase=above ? 1 : 0
        }
        // Leave room for the entire arc on the inside of a corner. Commit
        // to a side for the crossing, including a reversal partway through.
        let clearance=size+6
        if phase==0 || phase==1 {
            let forecast=cursor.x+max(-area.width/3,min(area.width/3,dx/dt*0.40))
            let buffer=clearance+size*0.48
            let side=easingX ? centre.x-last.x : anchor.x-cursor.x
            route=min(forecast,cursor.x)<area.minX+buffer ? 1 :
                max(forecast,cursor.x)>area.maxX-buffer ? -1 : (side>=0 ? 1 : -1)
        }
        let maxLag=0.96*size+12
        let steps=Int(ceil(dt*240)), ds=dt/Double(steps)
        for _ in 0..<steps {
            // Damping ratio 0.63 allows one small overshoot after release.
            let omega=22.0, damping=1.26*omega
            velocity.x += ((px-anchor.x)*omega*omega-damping*velocity.x)*ds
            velocity.y += ((py-anchor.y)*omega*omega-damping*velocity.y)*ds
            anchor.x += velocity.x*ds
            anchor.y += velocity.y*ds
            let direction=above ? 1.0 : -1.0
            rate += (direction/0.40-rate)*(1-exp(-ds/0.035))
            phase=clamp(phase+ds*rate)
            if phase==0 || phase==1 {rate=0}
        }
        let ex=anchor.x-px, ey=anchor.y-py
        let limit=max(1,hypot(ex,ey)/maxLag)
        func fitX(_ x:Double)->Double {max(area.minX+h,min(area.maxX-h,x))}
        let x=px+ex/limit
        anchor.x=fitX(x)
        if x != anchor.x {velocity.x=0}
        // If the pointer veers into the chosen corridor, round the corner
        // vertically while there is still space. Never flip the arc sideways.
        let room=route>0 ? area.maxX-cursor.x : cursor.x-area.minX
        let corner=smooth((clearance+size*0.48-room)/(size*0.48))
        let rise=smooth((phase-0.19)/0.62)*(1-corner)+(above ? corner : 0)
        let lag=ey/limit
        let bounded=min(lag,3)*(1-rise)+max(lag,-9)*rise
        anchor.y=py+bounded
        if abs(bounded-lag)>0.001 {velocity.y=0}
        let y=anchor.y+(2*rise-1)*(gap+4)
        let vy=max(area.minY+h,min(area.maxY-h,y))
        // The tile must clear the tip horizontally before crossing its
        // height. On a fast descent start sliding out as floor space runs out.
        let crossing=smooth(min(phase,1-phase)/0.22)
        let lead=max(12,min(size*2.8,-dy/dt*0.14))
        let floorLead=smooth(1-(py-area.minY-size-4)/lead)*(1-smooth(phase/0.5))
        let around=max(crossing,floorLead)
        let width=gap+size*0.19*4*rise*(1-rise)
        let arcX=fitX(cursor.x+route*width)
        var vx=anchor.x+(arcX-anchor.x)*around
        if !reset && (easingX || around>0 || (phase>0 && phase<1)) {
            let step=(size+28)*dt*9
            let oldX=centre.x+dx
            easingX=abs(vx-oldX)>step || around>0
            vx=fitX(oldX+max(-step,min(step,vx-oldX)))
        }
        if abs(vy-py)<h+4 && abs(vx-cursor.x)<h+4 {
            vx=fitX(cursor.x+route*(h+4))
        }
        centre=CGPoint(x:vx,y:vy)
        let arcSpeed=abs(rate)*sin(Double.pi*phase)*Double.pi*(gap+4)
        let speed=max(distance/dt,hypot(velocity.x,velocity.y)*0.75,arcSpeed)
        let target=1-exp(-max(0,speed-12)/(down ? 124:174))
        flight += (target-flight)*(1-exp(-dt/(target>flight ? 0.043:0.15)))
        if flight<0.001 {flight=0}
        let eyeTarget=flight>0.12 ? -1.0 : (cursor.x-centre.x)*(-sign)/gap
        gaze += (max(-1,min(1,eyeTarget))-gaze)*(1-exp(-dt/0.065))
        opacity = hide ? 1-smooth((idle-3.0)/0.32) : 1
        visible=opacity>0.005
        last=cursor; lastTime=t
    }
}
