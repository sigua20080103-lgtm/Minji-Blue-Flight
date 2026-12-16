import Foundation
import CoreGraphics

extension Pen {
    func gradient(_ width:Double,_ height:Double,_ a:Int,_ b:Int) {
        let g=CGGradient(colorsSpace:rgb,colors:[color(a),color(b)] as CFArray,locations:[0,1])!
        c.drawLinearGradient(g,start:.zero,end:CGPoint(x:0.12*width,y:height),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func cloud(_ x:Double,_ y:Double,_ scale:Double,_ shade:Int,_ alpha:Double=1) {
        scoped(x,y,0,scale,scale) {
            let outline=p(-150,120,[-170,42,-120,7,-72,25],[-80,-48,22,-96,59,-14],[96,-46,163,-3,147,55],[190,39,221,84,200,120])
            c.setAlpha(alpha); draw(outline,shade)
        }
    }
    func sky(_ seconds:Double) {
        let t=seconds*tau/4.8, shift=sin(t)
        gradient(720,400,0x86B3FF,0xECF8FF)
        for (i,xy) in [(168.0,60.0),(76,165),(234,114),(455,51),(585,77),(651,126),(600,255),(115,235),(297,317),(484,279)].enumerated() {
            let f=sin(2*t+Double(i)*1.3)
            scoped {
                c.setAlpha(0.3+0.35*(f+1.0))
                if i%3==0 { star(xy.0+shift*5,xy.1,6+2*f,white,0.17) }
                else {dot(xy.0+4*shift,xy.1,2.7+0.95*f,white)}
            }
        }
        let xx=11*cos(t)
        cloud(640+xx,246,1.24,0xE8F5FF,0.77)
        cloud(61-xx,232,1.01,0xE8F5FF,0.8)
        cloud(262+xx,364,1.6,0xE8F5FF)
        cloud(506+xx,365,1.2,0xE8F5FF)
        cloud(32-xx,271,1.10,white)
        cloud(235-xx,381,1.22,white)
        cloud(495-xx,394,1.47,white)
        cloud(712-xx,247,1.26,white)
        cloud(-20+xx,381,1.5,0xD5E9FF)
        cloud(730+xx,392,1.4,0xD5E9FF)
        star(83+xx,276,9+2*shift,0xFA8DC3,-0.11)
        star(639-xx,293,11-2*shift,0x76B8FF,0.17)
    }
}
private let tileSize=157.0
private let arena=CGRect(x:0,y:5,width:720,height:395)
private let home=CGPoint(x:179,y:335)
struct Shot {
    let frame:FlightFrame
    let pointer:CGPoint
}

func storyboard()->[Shot] {
    var motion=Motion(), director=PlayDirector()
    var shots=[Shot]()
    for idx in 0..<(240*4) {
        let t=Double(idx)/100
        let q=smooth((t-0.26)/1.07)-smooth((t-1.62)/1.06)
        let cursor=CGPoint(x:home.x+382*q,y:home.y-30*sin(q*Double.pi))
        let down=(2.94..<3.03).contains(t)
        motion.step(cursor,area:arena,size:tileSize,at:t,down:down,hide:false,hold:director.holdsOrientation(at:cursor,down:down))
        if idx==371 {director.request(.fall)}
        if idx==681 {director.request(.hello)}
        let frame=director.sample(t:t,cursor:cursor,area:arena,size:tileSize,motion:&motion,down:down,enabled:false,hide:false)
        if idx%4==0 { shots.append(Shot(frame:frame,pointer:cursor)) }
    }
    return shots
}
func scene(_ shot:Shot) ->CGImage {
    render(720,400) { c in
        let d=Pen(c:c)
        let pose=shot.frame.pose
        let t=pose.t
        d.sky(t)
        let px=shot.pointer.x, py=400-shot.pointer.y-14
        let click=pose.click
        let fx=shot.frame.centre.x-tileSize/2
        let fy=400-shot.frame.centre.y-tileSize/2
        let height=shot.frame.centre.y-0.435*tileSize
        let strength=clamp(1-height/110)
        if strength>0 {
            d.scoped {
                c.setAlpha(0.26*strength)
                d.draw(d.oval(fx+tileSize/2,390,38*strength+10,5),0x3D61D7)
            }
        }
        let scale=tileSize/272
        d.scoped(fx,fy,0,scale,scale) {
            c.setShadow(offset:CGSize(width:1,height:-5),blur:5,color:color(0x3857B6,0.23))
            c.beginTransparencyLayer(auxiliaryInfo:nil)
            d.companion(pose)
            c.endTransparencyLayer()
        }
        let link=t>=2.78 && t<3.58, w=link ? 8.0:2.0
        if click>=0 && click<0.46 {
            d.scoped(px,py) {
                c.setAlpha(1-smooth(click/0.46))
                let r=14+click*98
                d.draw(d.oval(0,0,r,r),nil,4,white)
            }
        }
        let s=1.98*(click<0 ? 1 : 1-0.16*sin(min(1,click/0.19)*Double.pi))
        d.scoped(px,py,0,s,s) {
            c.setShadow(offset:CGSize(width:1,height:-3),blur:3,color:color(0x3857B6,0.28))
            c.beginTransparencyLayer(auxiliaryInfo:nil)
            d.scoped(-w,-2) {d.systemPointer(link)}
            c.endTransparencyLayer()
        }
    }
}

@main struct Preview {
    static func main() {
        for i in [16,32,128,256,512] {
            for k in [1,2] {
                let n=i*k
                let im=render(n,n){ c in
                    let d=Pen(c:c)
                    let scale=Double(n)/1024
                    c.scaleBy(x:scale,y:scale)
                    let rect=CGRect(x:93,y:93,width:838,height:838)
                    let mask=CGPath(roundedRect:rect,cornerWidth:193,cornerHeight:193,transform:nil)
                    d.scoped {
                        c.setShadow(offset:CGSize(width:0,height:-13*scale),blur:23*scale,color:color(0x11244A,0.26))
                        d.draw(mask,white)
                    }
                    d.clip(mask) {
                        d.gradient(1024,1024,0x4877FE,0xA5E7FF)
                        d.cloud(267,866,2.6,0xE0F7FF)
                        d.cloud(729,853,2.7,white)
                        d.scoped(475,451,0,3.45,3.45) {d.heroine(Pose(t:0.42,speed:0.35,looking:-0.24))}
                        d.star(786,263,56,0xFFF4A2,0.18)
                        d.star(848,361,27,0xFFFFFF,0.2)
                        d.scoped(164,584,-0.15,13.2,13.2){d.arrow()}
                    }
                }
                let suffix=k==2 ? "@2x":""
                png(im,URL(fileURLWithPath:"work/AppIcon.iconset/icon_\(i)x\(i)\(suffix).png"))
            }
        }
        let shots=storyboard()
        DispatchQueue.concurrentPerform(iterations:shots.count){ f in
            autoreleasepool {
                png(scene(shots[f]),URL(fileURLWithPath:String(format:"work/frames/%03d.png",f)))
            }
        }
    }
}
