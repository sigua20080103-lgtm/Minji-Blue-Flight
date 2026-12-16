import Foundation
import CoreGraphics

let screen=CGRect(x:0,y:0,width:1512,height:982)
let stage=CGRect(x:0,y:80,width:1512,height:880)
let point=CGPoint(x:740,y:600)
func dist(_ a:CGPoint,_ b:CGPoint)->Double {hypot(a.x-b.x,a.y-b.y)}
var errors=0, n=0
func expect(_ ok: Bool,_ msg:String) {
    if !ok { if errors<15 { print("FAIL",msg) };errors+=1 }
}
struct Session {
    var m=Motion(), director=PlayDirector()
    var t=0.0, down=false, enabled=false, hide=false
    var c=point
    @discardableResult mutating func tick() -> FlightFrame {
        m.step(c,area:screen,size:58,at:t,down:down,hide:hide,hold:director.holdsOrientation(at:c,down:down))
        let frame=director.sample(t:t,cursor:c,area:stage,size:58,motion:&m,down:down,enabled:enabled,hide:hide)
        t+=1/60
        n+=1
        return frame
    }
}
for kind in Stunt.allCases {
    var s=Session()
    s.director.request(kind)
    var start = -1.0
    for i in 0..<500 {
        let f=s.tick()
        if f.onStage && start<0 {start=s.t-1/60}
        if i<11 {expect(!f.onStage,"premature manual")}
    }
    expect(start>=0.19 && start<0.23,"manual start")
    expect(s.director.attempts==1,"manual count")
    expect(!s.tick().onStage,"manual end")
    for byClick in [false,true] {
        var r=Session()
        r.director.request(kind)
        for _ in 0..<60 {r.tick()}
        r.c.x+=1
        expect(r.tick().onStage,"minor movement")
        if byClick {r.down=true} else {r.c.x+=5}
        expect(r.tick().onStage,"missing recovery")
        for _ in 0..<24 {r.tick()}
        let f=r.tick()
        expect(!f.onStage && f.centre==r.m.centre,"cancel \(kind)")
    }
    var reset=Session()
    reset.director.request(kind)
    for _ in 0..<30 {reset.tick()}
    reset.director.reset(at:reset.t)
    expect(!reset.tick().onStage,"reset")
}
for test in 0...3 {
    var r=Session()
    r.enabled = test != 0
    r.down = test == 1
    r.hide = test == 2
    for i in 0..<2500 {
        if test==3 {r.c.x=700+50*sin(Double(i)/60)}
        r.tick()
    }
    expect(r.director.attempts==0,"unexpected random \(test)")
}
var r=Session(enabled:true)
var actions:[Stunt]=[], active=false
var previousEnd=0.0
for _ in 0..<20000 {
    let f=r.tick()
    if f.onStage && !active {
        let t=r.t-1/60
        if actions.isEmpty { expect(t>=0.9 && t<1.22,"first action time") }
        else { expect(t-previousEnd>=7.999 && t-previousEnd<14.02,"next action time") }
        let fields=Mirror(reflecting:r.director).children
        let last=fields.first(where:{$0.label=="last"})!.value as! Stunt
        expect(actions.last != last,"immediate repeat")
        actions.append(last)
    }
    if !f.onStage && active { previousEnd=r.t-1/60 }
    active=f.onStage
}
expect(actions.first == .fall,"first random")
for i in stride(from:1,through:actions.count-6,by:6) {expect(Set(actions[i..<(i+6)]).count==6,"shuffle bag")}
print("Random",actions.count,"events",actions.map{$0.rawValue})
for kind in Stunt.allCases {
    var intersects=0, samples=0, flat=0, worst=0.0
    for size in [42.0,58,78,104] {
        for x in [5.0,440,740,1509] {
            for y in [2.0,107,278,650,860,981] {
                let c=CGPoint(x:x,y:y)
                var m=Motion();m.step(c,area:screen,size:size,at:0,down:false,hide:false)
                let show=Show(kind,at:0,from:m.centre,cursor:c,area:stage,size:size,turn:m.turn)
                var prev=show.sample(0).centre
                expect(dist(m.centre,prev)<0.001,"start \(kind)")
                for j in 1...300 {
                    let f=show.sample(show.length*Double(j)/300)
                    let p=f.centre
                    if abs(p.x-x)<size*0.5 && abs(p.y-y)<size*0.5 {intersects+=1}
                    if p.y==prev.y {flat+=1}
                    worst=max(worst,dist(p,prev)/size)
                    expect(screen.contains(p),"off-screen \(kind)")
                    expect(abs(f.pose.turn)<=1.00001,"turn")
                    prev=p
                    samples+=1
                }
                expect(dist(m.centre,prev)<0.0001,"end \(kind)")
            }
        }
    }
    print(kind,"samples",samples,"tile over cursor",intersects,"flat y",flat,"max normalized jump",worst)
}
print("samples",n,"errors",errors)
exit(errors > 0 ? 1:0)
