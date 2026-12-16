import Foundation
import CoreGraphics

enum Stunt: Int, CaseIterable {
    case fall, loop, tumble, hello, nap, love
    var label:String {
        switch self {
        case .fall: return "掉下来，跑回去"
        case .loop: return "绕着星星飞"
        case .tumble: return "空中翻跟头"
        case .hello: return "眨眼挥手"
        case .nap: return "打个小盹"
        case .love: return "爱心三连"
        }
    }
}
struct FlightFrame {
    var centre:CGPoint
    var pose:Pose
    var onStage=false
    var opacity=1.0
    var scale=1.0
}

struct Show {
    let kind:Stunt
    let start:Double
    let origin:CGPoint
    let cursor:CGPoint
    let bounds:CGRect
    let size:Double
    let initialTurn:Double
    let dir:Double
    let floorY:Double
    let drop:Double
    let runTime:Double
    let climb:Double
    let reach:Double

    init(_ kind:Stunt, at t:Double, from p:CGPoint, cursor:CGPoint, area:CGRect, size s:Double, turn:Double) {
        self.kind=kind; start=t; origin=p; self.cursor=cursor
        bounds=area; size=s; initialTurn=turn
        dir = p.x>area.midX ? -1:1
        floorY=area.minY+0.435*s
        let distance=max(0,p.y-floorY)
        drop=max(0.40,min(0.97,sqrt(distance/1540)))
        let space=max(0,max(p.x-area.minX,area.maxX-p.x)-s*0.55)
        reach=min(space,min(max(3.7*s,area.width*0.16),s*5.3))
        runTime=max(0.62,min(1.18,0.98*reach/(s*4.0)))
        climb=max(0.50,min(0.98,0.44+distance/1770))
    }
    var arrival:Double { (kind == .fall || kind == .loop) ? -dir : initialTurn }
    var length:Double {
        switch kind {
        case .fall: return drop+0.54+runTime+climb+0.24
        case .loop: return 2.44
        case .tumble: return 1.58
        case .hello: return 1.97
        case .nap: return 3.42
        case .love: return 2.20
        }
    }
    func sample(_ time:Double) -> FlightFrame {
        let a=max(0,time-start)
        var p=origin, model=Pose(t:time,looking:-0.74,turn:initialTurn)
        let q=clamp(a/length), envelope=smooth(a/0.17)*smooth((length-a)/0.21)
        let s=size
        let upRoom=max(0,bounds.maxY-origin.y-0.52*s)
        let vertical:Double = upRoom>(origin.y-bounds.minY-s/2) ? 1:-1
        let room=max(upRoom,origin.y-bounds.minY-s/2)
        func mix(_ x:Double,_ y:Double,_ t:Double)->Double {x+(y-x)*t}
        switch kind {
        case .fall:
            let after=a-drop, walking=after-0.54, jumping=walking-runTime
            let landing=origin.x+dir*reach
            let foot=origin.x+dir*min(s*0.57,reach*0.17)
            let throwAngle = min(0.70*s, max(0.16*s,upRoom*0.28))
            if after<0 {
                // A ballistic takeoff with horizontal momentum and a soft impact.
                let r=clamp(a/drop)
                p.x=mix(origin.x,landing,1-pow(1-r,1.26))
                p.y=mix(origin.y,floorY,r*r)+4*throwAngle*r*(1-r)
                model.turn=mix(initialTurn,dir,smooth(a/0.13))
                model.speed=0.78*sin(r*Double.pi)
                model.roll=dir*0.28*sin(r*Double.pi)
                model.squash = -0.48*sin(r*Double.pi)
            } else if walking<0 {
                let first=after<0.335
                let r=first ? after/0.335 : (after-0.335)/0.205
                p.x=landing
                p.y=floorY+(first ? 0.53 : 0.16)*s*4*r*(1-r)
                model.squash=(first ? 1:0.58)*max(0,1-5*r)
                model.turn=dir*(1-2*smooth((after-0.16)/0.19))
                model.cheer=0.91*sin(after/0.54*Double.pi)
                model.wink=after<0.15
            } else if jumping<0 {
                let r=walking/runTime
                let n=max(2,round(abs(landing-foot)/(s*1.15)))
                model.stride=tau*n*r
                model.run=smooth(walking/0.07)*smooth(-jumping/0.10)
                model.turn = -dir
                p.x=mix(landing,foot,r-0.045*sin(tau*r))
                p.y=floorY+s*0.098*pow(sin(model.stride),2)
                model.squash=0.68*smooth((jumping+0.115)/0.115)
            } else {
                let r=clamp(jumping/(climb+0.24))
                let lift=min(upRoom,0.78*s)
                p.x=mix(foot,origin.x,smooth(r))
                // Coast back on one arc. Both the vertical and horizontal
                // velocities tend to zero without a second settle-down movement.
                p.y=mix(floorY,origin.y,1-pow(1-r,3))+lift*11*r*r*r*pow(1-r,2)
                model.turn = -dir
                model.speed=0.73*pow(sin(Double.pi*r),2)
                model.squash=0.68*(1-smooth(jumping/0.085))-0.44*pow(sin(r*Double.pi),2)
            }
        case .loop:
            let angle=tau*smooth(q)
            p.x+=dir*min(1.35*s,reach/2)*(1-cos(angle))
            let nearEdge=min(upRoom,origin.y-bounds.minY-s/2)<s*1.17
            let arc=nearEdge ? sin(angle/2)*(1+0.88*sin(angle)) : sin(angle)
            p.y+=vertical*min(1.17*s,room*0.63)*arc
            model.speed=envelope*0.98
            model.turn=mix(initialTurn,dir*(1-2*smooth((q-0.45)/0.10)),smooth(a/0.21))
            model.roll=0.33*vertical*sin(2*angle)
            model.cheer=envelope
        case .tumble:
            let h=pow(sin(q*Double.pi),2)
            p.x+=dir*min(s*1.65,reach)*h
            p.y+=vertical*min(1.22*s,room*0.7)*h
            model.roll=dir*tau*smooth((q-0.18)/0.64)
            model.squash=0.8*(sin(q*Double.pi*3))*envelope
            model.cheer=h
            model.wink=q>0.61 && q<0.82
        case .hello:
            model.waveHand=envelope
            model.wink=(a>0.28 && a<0.56) || (a>1.21 && a<1.47)
            p.y+=s*0.104*abs(sin(a*5.8))*envelope
            model.cheer=0.56*envelope
        case .nap:
            model.sleepy=smooth(a/0.46)*smooth((length-a)/0.29)
            model.squash=model.sleepy*(0.28+0.26*sin(a*5.0))
            p.y-=0.12*s*model.sleepy
            p.y+=s*0.14*smooth(1-abs(a-3.10)/0.32)
        case .love:
            let timeInBeat=a.truncatingRemainder(dividingBy:0.74)
            model.click=timeInBeat
            let jump:Double=origin.y<cursor.y ? -1 : 1
            p.y+=jump*0.21*s*sin(Double.pi*timeInBeat/0.74)*envelope
            p.x+=dir*0.19*s*sin(tau*q)*envelope
        }
        let minY=min(origin.y,floorY), maxY=max(origin.y,bounds.maxY-size*0.50)
        p.y=max(minY,min(maxY,p.y))
        p.x=max(min(origin.x,bounds.minX+s/2),min(max(origin.x,bounds.maxX-s/2),p.x))
        return FlightFrame(centre:p,pose:model,onStage:true)
    }
}

// A quintic blend has no residual velocity or acceleration at either end.
private func ease(_ t:Double)->Double {
    let x=clamp(t)
    return x*x*x*(10+x*(6*x-15))
}
private func join(_ frame:FlightFrame, _ live:FlightFrame, _ weight:Double)->FlightFrame {
    let u=ease(weight)
    func b(_ x:Double,_ y:Double)->Double {x+(y-x)*u}
    var f=frame, a=frame.pose
    let z=live.pose
    f.centre=CGPoint(x:b(f.centre.x,live.centre.x),y:b(f.centre.y,live.centre.y))
    a.t=z.t
    a.speed=b(a.speed,z.speed); a.looking=b(a.looking,z.looking)
    a.turn=b(a.turn,z.turn)
    a.roll=atan2(sin(a.roll),cos(a.roll))*(1-u)
    a.squash*=1-u; a.run*=1-u; a.cheer*=1-u
    a.waveHand*=1-u; a.sleepy*=1-u
    if z.click>=0 {a.click=z.click;a.tap=z.tap;a.gestureWeight=u}
    else if a.click>=0 { a.gestureWeight*=1-u }
    if u>0.5 {a.wink=z.wink}
    f.pose=a;f.onStage=true;f.opacity=b(frame.opacity,live.opacity)
    return f
}

// Blend in live coordinates rather than rewinding to the starting position.
struct PlayDirector {
    private var current:Show?
    private var queue:[Stunt] = []
    private var manual:Stunt?
    private var firstDelay=Double.random(in:0.90...1.20)
    private var resting:(until:Double,point:CGPoint)?
    private var last:Stunt?
    private var recovery:(t:Double, frame:FlightFrame, duration:Double)?
    private var opening=true
    private(set) var attempts=0
    mutating func request(_ kind:Stunt) { manual=kind;current=nil;recovery=nil }
    mutating func rest(after t:Double,at cursor:CGPoint) {
        resting=(t+Double.random(in:8...14),cursor)
        firstDelay=Double.random(in:0.90...1.20)
    }
    mutating func reset(at t:Double) {
        current=nil; manual=nil; recovery=nil; lastPresented=nil
        resting=nil; firstDelay=Double.random(in:0.90...1.20)
    }
    private mutating func choose()->Stunt {
        if opening { opening=false; return .fall }
        if queue.isEmpty {
            queue=Stunt.allCases.shuffled()
            if queue.last==last {queue.swapAt(0,queue.count-1)}
        }
        return queue.removeLast()
    }
    // A tiny wobble during a gesture must not flip which side of the pointer the
    // pet is on. The spring still runs; a deliberate motion interrupts immediately.
    func holdsOrientation(at cursor:CGPoint,down:Bool)->Bool {
        guard !down,let act=current else {return false}
        return hypot(cursor.x-act.cursor.x,cursor.y-act.cursor.y)<=4
    }
    mutating func sample(t:Double, cursor:CGPoint, area:CGRect, size:Double,
                         motion:inout Motion, down:Bool, enabled:Bool, hide:Bool) -> FlightFrame {
        let movement=motion.centre
        var normal=FlightFrame(centre:movement,pose:Pose(t:t,speed:motion.flight,click:motion.sinceClick,looking:motion.gaze,down:down,turn:motion.turn,tap:motion.tap),opacity:motion.opacity)
        // Count the first delay from the latest stop. Ignore a small wobble
        // after a show so the longer rest is not accidentally skipped.
        let interacted=down || motion.sinceClick==0
        if let pause=resting, hypot(cursor.x-pause.point.x,cursor.y-pause.point.y)>4 {
            resting=nil
        }
        if let act=current {
            let elapsed=t-act.start
            let remaining=act.length-elapsed
            let f=act.sample(min(t,act.start+act.length))
            if interacted || hypot(cursor.x-act.cursor.x,cursor.y-act.cursor.y)>4 {
                let dist=hypot(f.centre.x-movement.x,f.centre.y-movement.y)
                let start=lastPresented ?? f
                recovery=(t,start,min(0.39,0.17+dist/2700))
                current=nil;lastPresented=nil
                resting=nil
                firstDelay=Double.random(in:0.90...1.20)
            } else {
                // Inherit the heading of the return flight while the animation
                // controls the pose. Never perform a final about-face to match idle.
                if remaining<0.56 {
                    motion.land(facing:act.arrival)
                    normal.pose.turn=motion.turn
                }
                if remaining<=0 {
                    current=nil; lastPresented=nil
                    rest(after:t,at:cursor)
                } else {
                    let tail=act.kind == .fall ? 0.38 : 0.30
                    let result=join(f,normal,max(1-elapsed/0.105,1-remaining/tail))
                    lastPresented=result
                    return result
                }
            }
        }
        // A confirmed click already supplies the first animation at this stop.
        // Schedule once on release, including when it interrupts a show.
        if motion.sinceClick==0 {
            rest(after:t+Tap.duration,at:cursor)
        }
        if let rec=recovery {
            let q=clamp((t-rec.t)/rec.duration)
            if q<1 {
                var f=join(rec.frame,normal,q)
                let distance=hypot(movement.x-rec.frame.centre.x,movement.y-rec.frame.centre.y)
                let extra=smooth(distance/(size*1.5))*pow(sin(Double.pi*q),2)
                f.pose.speed += (1-f.pose.speed)*extra
                return f
            }
            recovery=nil
        }
        guard !down else {return normal}
        if let requested=manual {
            if motion.idle<0.19 {return normal}
            manual=nil
            current=Show(requested,at:t,from:movement,cursor:cursor,area:area,size:size,turn:motion.turn)
        } else if enabled && !hide && t >= (resting?.until ?? 0) && motion.idle>=firstDelay && motion.sinceClick<0 {
            current=Show(choose(),at:t,from:movement,cursor:cursor,area:area,size:size,turn:motion.turn)
        }
        if let act=current {
            attempts+=1;last=act.kind
            normal.onStage=true;lastPresented=normal
        }
        return normal
    }
    private var lastPresented:FlightFrame?
}

// Motion and the playback cue use the same clock. Reach the actual centre of
// the Dock tile even if it is closer to the display edge than half the panel.
struct MusicTrip {
    let start:Double
    let origin:CGPoint
    let target:CGPoint
    let initialTurn:Double
    let bounds:CGRect
    let size:Double
    var contact:Double {start+min(1.18,0.52+hypot(origin.x-target.x,origin.y-target.y)/2100)}
    var arrival:Double {contact+0.10}
    var departure:Double {arrival+0.40}
    var end:Double {departure+1.16}
    func sample(_ t:Double, live:FlightFrame)->FlightFrame {
        if t>=end {return live}
        let returning=t>=departure
        let u=returning ? clamp((t-departure)/(end-departure)) : clamp((t-start)/(contact-start))
        let q=smooth(u)
        let a=returning ? target : origin, b=returning ? live.centre : target
        let side=target.x>origin.x ? 1.0 : -1.0
        let sign=returning ? -side : side
        let arch=sin(Double.pi*q)
        let distance=hypot(b.x-a.x,b.y-a.y)
        // Bow out toward the free side of the desktop, then dive into the
        // note. The return takes the opposite arc and tracks the live cursor.
        let bend=min(158,0.14*distance)*arch
        let x=a.x+(b.x-a.x)*q+sign*bend
        let y=a.y+(b.y-a.y)*q+min(0.16*abs(b.y-a.y),96)*arch
        let point=CGPoint(x:max(bounds.minX,min(bounds.maxX,x)),y:max(bounds.minY,min(bounds.maxY,y)))
        var pose=Pose(t:t,speed:pow(max(0,arch),0.62),looking:-0.85,turn:sign)
        if !returning {pose.turn=initialTurn+(sign-initialTurn)*smooth(u/0.20)}
        pose.roll = sign*(returning ? -0.32 : 0.41)*arch
        pose.cheer=0.86*arch
        if returning && u>0.05 && u<0.69 {
            pose.click=(u-0.05)*(end-departure)
            pose.tap = .dance
        }
        let sink=smooth((t-contact-0.015)/0.255)
        let visible=returning ? smooth(u/0.19) : 1-smooth((t-arrival-0.015)/0.155)
        if !returning && t>=contact {
            pose.squash=0.74*sin(Double.pi*clamp((t-contact)/0.18))
            pose.wink=t>=contact+0.04
        }
        var frame=FlightFrame(centre:point,pose:pose,onStage:true,opacity:visible)
        if returning && u>0.71 {frame=join(frame,live,(u-0.71)/0.29)}
        frame.scale=0.14+0.86*(returning ? smooth(u/0.24) : 1-sink)
        return frame
    }
}
