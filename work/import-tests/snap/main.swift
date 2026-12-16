import Foundation
import CoreGraphics
let screen=CGRect(x:0,y:0,width:1512,height:982)
let stage=CGRect(x:0,y:80,width:1512,height:880)
func dist(_ a:CGPoint,_ b:CGPoint)->Double {hypot(a.x-b.x,a.y-b.y)}
func pos(_ x:Double,_ y:Double)->CGPoint{CGPoint(x:x,y:y)}
func run(kind:Stunt,scenario:Int,rate:Double,size:Double)->String {
    var m=Motion(), d=PlayDirector()
    var point=pos(740,600)
    var last:FlightFrame?
    var start=0.0
    let dt=1/rate
    var turnMin=1.0,turnMax = -1.0
    for i in 0..<Int(6*rate) {
        let t=Double(i)*dt
        var down=false
        if scenario==1 && i>Int(0.5*rate) {point=pos(740,604)}
        if scenario==2 {point=pos(740,t<0.5 ? size+17:size+15)}
        if scenario==3 && t<0.37 {point=pos(300+1800*t,600)}
        if scenario==4 {point=pos(740, t<0.5 ? 600:599); down=t>0.6 && t<0.76}
        if scenario==5 && t>0.5 && t<0.8 {point.x = 740 + 3.5*sin(t*20)}
        if scenario==6 && t>0.5 && t<0.8 {point.x=740+12*sin(t*20)}
        if scenario==7 { point=pos(740,t<0.5 ? 600:601);down = t>0.7 && t<1}
        if i==0 {d.request(kind)}
        m.step(point,area:screen,size:size,at:t,down:down,hide:false,hold:d.holdsOrientation(at:point,down:down))
        let f=d.sample(t:t,cursor:point,area:stage,size:size,motion:&m,down:down,enabled:false,hide:false)
        if let old=last {
            if !old.onStage && f.onStage {start=t}
            if scenario==4 || scenario==7 {
                if t>=0.7 && t<1.1 {
                    turnMin=min(turnMin,f.pose.turn); turnMax=max(turnMax,f.pose.turn)
                }
            }
            if old.onStage && !f.onStage {
                let dist0=dist(old.centre,f.centre)
                let dt0=abs(old.pose.turn-f.pose.turn)
                let dg=abs(old.pose.looking-f.pose.looking)
                let ds=abs(old.pose.speed-f.pose.speed)
                return [t-start,dist0,dt0,dg,ds,turnMin,turnMax].map {String(format:"%.3f",$0)}.joined(separator:" ")
            }
        }
        last=f
    }
    return "missing"
}
print("scenario stunt elapsed jump Δturn Δgaze Δspeed turnmin turnmax")
for j in 0...7 {
    for k in Stunt.allCases {print(j,k,run(kind:k,scenario:j,rate:60,size:58))}
}
