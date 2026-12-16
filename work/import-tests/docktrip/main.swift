import Foundation
import CoreGraphics

// A geometry and timing test only. Models FlightController's one-shot arrival
// condition without touching the Dock, Apple Music or any GUI.
let screen = CGRect(x:0,y:0,width:1710,height:1107)
let dock = CGPoint(x:564.5,y:30.5)
func separation(_ a:CGPoint,_ b:CGPoint)->Double { hypot(a.x-b.x,a.y-b.y) }
func fmt(_ d:Double)->String { String(format:"%.4f",d) }
let epoch=17.031
func liveFrame(_ t:Double)->FlightFrame {
    let u=t-epoch
    let p=CGPoint(x:1220-104*u+22*sin(u*2.2),y:617+72*cos(u*1.8))
    return FlightFrame(centre:p,pose:Pose(t:t,speed:0.36,looking:-0.50,turn:-1))
}

var failures=0, frames=0, trips=0
var worstTarget=0.0, worstReturn=0.0, worstDelay=0.0
func test(_ size:Double,_ hz:Double,_ launch:CGPoint) {
    let trip = MusicTrip(start:epoch,origin:launch,target:dock,initialTurn:1,
                         bounds:screen,size:size)
    let label="\(Int(size))pt \(Int(hz))Hz origin=\(Int(launch.x))"
    let dt=1/hz
    var seen=Set<String>()
    func check(_ ok:Bool,_ key:String,_ value:Double = 0) {
        if !ok && seen.insert(key).inserted {
            failures+=1
            print("FAIL",label,key,fmt(value))
        }
    }
    func at(_ t:Double)->FlightFrame { trip.sample(t,live:liveFrame(t)) }
    let a=trip.arrival, b=trip.end
    check(a>epoch && b>a && b<epoch+10,"invalid duration",b-epoch)
    guard a>epoch && b>a && b<epoch+10 else {return}
    trips+=1
    let first=at(epoch)
    check(separation(first.centre,launch)<0.01,"launch error",separation(first.centre,launch))
    check(first.opacity>=0.98 && first.scale>=0.98,"already shrinking on launch")
    // This catches a full-tile y>=size/2 clamp for sizes 78 and 104.
    var targetError=0.0
    for offset in [-0.005,-0.0001,0.0,0.0001,0.005] {
        let f=at(a+offset)
        let err=separation(f.centre,dock)
        targetError=max(targetError,err)
        check(err<=0.5,"icon centre missed within ±5ms of playback",err)
        if size>61 { check(f.centre.y<size/2,"blocked at size/2",f.centre.y) }
    }
    worstTarget=max(worstTarget,targetError)
    let onCue=at(a)
    check(onCue.opacity>0.05 && onCue.scale>0.15,"invisible before playback",onCue.opacity)
    let touchdown=at(a-0.085)
    check(separation(touchdown.centre,dock)<0.5 && touchdown.opacity>=0.88,
          "expected icon contact about 0.10s before playback",separation(touchdown.centre,dock))
    let gone=at(a+0.18)
    check(gone.opacity<=0.01,"not hidden after playback",gone.opacity)
    check(gone.scale<=0.35,"not tucked into icon after playback",gone.scale)
    check(separation(gone.centre,dock)<=0.5,"left icon before disappearing")

    let chord=separation(launch,dock)
    var bow=0.0, reachScale=0.0, compressed=false
    var visibleContact:Double?, firstShrink:Double?, firstHidden:Double?
    var sentPlayback=false, cues=0, delay=0.0
    var maxSpeed=0.0, lastResidual=0.0, finalRelativeSpeed=0.0
    var visibleReturn=false
    var prev=first
    let n=Int(ceil((b-epoch)*hz))+2
    for i in 0...n {
        let t=epoch+Double(i)*dt
        let f=at(t), live=liveFrame(t)
        let d=separation(f.centre,dock)
        frames+=1
        check(f.centre.x.isFinite && f.centre.y.isFinite && screen.contains(f.centre),"outside screen")
        check((0.0...1.00001).contains(f.opacity) && f.scale.isFinite && f.scale>=0,"invalid scale/alpha")
        if i>0 {
            let speed=separation(f.centre,prev.centre)*hz
            maxSpeed=max(maxSpeed,speed)
            check(speed<5.0*chord,"discontinuous travel (pt/s)",speed)
        }
        if t<a+0.18 {
            let cross=(dock.x-launch.x)*(f.centre.y-launch.y)-(dock.y-launch.y)*(f.centre.x-launch.x)
            bow=max(bow,abs(cross)/chord)
            if d<=2 && f.opacity>=0.88 {
                reachScale=max(reachScale,f.scale)
                if f.scale>=0.82 && visibleContact==nil { visibleContact=t }
            }
            if f.scale<0.82 || f.opacity<0.85 {
                if firstShrink==nil {firstShrink=t}
                check(d<=5,"shrinking before reaching icon",d)
            }
            if d<=2 && f.scale<0.72 && f.opacity>0.02 { compressed=true }
            if f.opacity<0.005 && firstHidden==nil {firstHidden=t}
        } else if t<b && f.opacity>0.80 && d>40 { visibleReturn=true }
        // FlightController fires once on the first tick at/after arrival.
        if !sentPlayback && t>=a {
            sentPlayback=true; cues+=1; delay=t-a
            check(d<=0.5 && f.opacity>0.01,"trigger tick missing visible contact",d)
            check(delay>=0 && delay<=dt+1e-8,"unexpected cue delay",delay)
        }
        if t<b && t+dt>=b-1e-9 {
            lastResidual=separation(f.centre,live.centre)
            let nextLive=liveFrame(t+dt)
            let next=at(t+dt)
            let ex=(next.centre.x-f.centre.x)-(nextLive.centre.x-live.centre.x)
            let ey=(next.centre.y-f.centre.y)-(nextLive.centre.y-live.centre.y)
            finalRelativeSpeed=hypot(ex,ey)*hz
            check(lastResidual<1.0,"moving pointer handoff jump",lastResidual)
            check(abs(f.pose.turn-live.pose.turn)<0.05 && abs(f.scale-live.scale)<0.04 &&
                  abs(f.opacity-live.opacity)<0.04,"pose/size/alpha mismatch at handoff")
        }
        prev=f
    }
    check(cues==1,"expected exactly one cue",Double(cues))
    check(bow>5,"outbound path too straight",bow)
    check(visibleContact != nil,"no clear full-size icon contact",reachScale)
    check(compressed,"no visible shrinking at icon")
    if let touch=visibleContact, let shrink=firstShrink { check(touch<shrink,"shrink began before contact") }
    if let hidden=firstHidden {
        check(hidden>=a+0.10 && hidden<=a+0.18+dt,"unexpected disappearance relative to playback",hidden-a)
    }
    check(visibleReturn,"return never became visible")
    // Probe either side of the exact end as well as simulated display ticks.
    for offset in [-0.001,0.0,0.001,0.14] {
        let t=b+offset
        let f=at(t), live=liveFrame(t)
        let residual=separation(f.centre,live.centre)
        check(residual<0.02,"end not matched to moving pointer",residual)
        if offset>=0 {
            check(!f.onStage && f.opacity==live.opacity && f.scale==live.scale &&
                  f.pose.turn==live.pose.turn && f.pose.speed==live.pose.speed,"not back in live motion")
        }
    }
    worstReturn=max(worstReturn,lastResidual)
    worstDelay=max(worstDelay,delay)
    print(label,"arc",fmt(bow),"touch scale",fmt(reachScale),"target err",fmt(targetError),
          "cue lag ms",fmt(1000*delay),"last residual",fmt(lastResidual),
          "relative pt/s",fmt(finalRelativeSpeed),"peak pt/s",fmt(maxSpeed))
}

for size in [42.0,58.0,78.0,104.0] {
    for hz in [30.0,60.0,120.0] {
        test(size,hz,CGPoint(x:1338.5,y:1006.5))
        test(size,hz,CGPoint(x:308.0,y:1017.5))
    }
}
print("Dock trips",trips,"frames",frames,"worst target error",fmt(worstTarget),
      "worst return error",fmt(worstReturn),"max cue lag ms",fmt(worstDelay*1000),"failures",failures)
if failures>0 { exit(1) }
print("PASS arc, icon contact, shrink, cue tick and moving-cursor handoff")
