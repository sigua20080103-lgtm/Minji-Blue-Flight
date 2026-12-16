import CoreGraphics
import Foundation
let screen=CGRect(x:0,y:0,width:1440,height:900)
var events=0, minFirst=99.0,maxFirst=0.0,minRest=99.0,maxRest=0.0
for hz in [30.0,60,120] {
    var motion=Motion(), director=PlayDirector(),t=0.0, count:UInt32=0
    let base=CGPoint(x:420,y:270)
    var c=base, enabled=false
    @discardableResult func step(_ button:Int=0,_ frames:Int=1) -> FlightFrame {
        var out:FlightFrame!
        let down=button != 0
        for _ in 0..<frames {
            motion.step(c,area:screen,size:78,at:t,down:down,hide:false,hold:director.holdsOrientation(at:c,down:down),left:button==1,leftCount:count)
            out=director.sample(t:t,cursor:c,area:screen,size:78,motion:&motion,down:down,enabled:enabled,hide:false)
            t+=1/hz
            if motion.sinceClick==0 {events+=1}
        }
        return out
    }
    let start=events
    step()
    step(2,3);step()
    count+=1;step(1,Int(0.7*hz));step()
    count+=1;step(1);c.x+=6;step(1);c=base;step()
    precondition(start==events,"non-tap fired")
    var previous:Tap?
    for _ in 0..<8 {
        var bag=Set<Tap>()
        for _ in 0..<5 {
            count+=1
            if events%3 != 0 {step(1,2)} // include down-up pairs between polls
            let f=step()
            precondition(motion.sinceClick==0 && f.pose.click==0 && f.pose.tap==motion.tap)
            precondition(previous != motion.tap && !bag.contains(motion.tap))
            previous=motion.tap
            bag.insert(motion.tap)
            let mid=step(0,Int(hz*0.25)).pose.performingTap()
            switch motion.tap {
            case .wave: precondition(mid.wink && mid.waveHand>0.9)
            case .heart: precondition(mid.joy>0.9)
            case .spring: precondition(mid.run>0.4 && mid.bounce < -7)
            case .dance: precondition(mid.run>0.8)
            case .spin: precondition(mid.roll>0.7)
            }
            let end=step(0,Int(hz*0.62))
            precondition(end.pose.click<0 && end.pose.performingTap().roll==0)
        }
        precondition(bag.count==5)
    }
    precondition(events==start+40)
    for _ in 0..<10 {count+=1;step(1);step()}
    precondition(events==start+50)
    enabled=true
    for i in 0..<24 {
        c.x+=i%2==0 ? 18 : -18
        step()
        let now=t
        while !step().onStage {precondition(t-now<1.25)}
        let first=t-now
        precondition(first>=0.899 && first<1.24)
        minFirst=min(minFirst,first);maxFirst=max(maxFirst,first)
        while step().onStage {precondition(t-now<6)}
        let end=t
        c.x+=0.8
        while !step().onStage {precondition(t-end<14.05)}
        minRest=min(minRest,t-end);maxRest=max(maxRest,t-end)
        precondition(t-end>=7.999)
        while step().onStage {precondition(t-end<20)}
    }
    print("PASS",hz,"Hz")
}
print("PASS",events,"taps, first",minFirst,maxFirst,"s, rest",minRest,maxRest,"s")
