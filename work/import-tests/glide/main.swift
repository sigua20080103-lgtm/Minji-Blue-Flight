import Foundation
import CoreGraphics
let area=CGRect(x:0,y:0,width:1512,height:982)
let hz=60.0
var failed=0, maxv=0.0, shots=0, worst=""
for size in [42.0,58,78,104] {
    for rise in [1.0,-1.0] {
        for sx in [-1.0,1.0] {
            for x0 in stride(from:0.0,through:3.6*size,by:0.2*size) {
                for dx in [-700.0,-300,-150,-40,0,40,150,300,700] {
                    for speed in [50.0,230,600,1050] {
                        var m=Motion(),last=CGPoint.zero
                        var caseFailed=false
                        for i in -24...42 {
                            let t=Double(i)/hz
                            let xf=min(area.width,max(0,x0+dx*t))
                            let p=CGPoint(x:sx<0 ? xf : area.width-xf, y:max(0,(rise>0 ? 1.58 : 1.0)*size+16+rise*speed*t))
                            m.step(p,area:area,size:size,at:t+1.0,down:false,hide:false)
                            let z=CGPoint(x:m.centre.x-p.x,y:m.centre.y-p.y)
                            let jump=hypot(z.x-last.x,z.y-last.y)
                            let ratio=jump/(size+28)
                            if i > -24 && ratio>maxv {maxv=ratio;worst="s=\(size) sx=\(sx) x0=\(x0) rise=\(rise) speed=\(speed) dx=\(dx) i=\(i) \(p) \(last) --> \(z)"}
                            if i > -24 && ratio>0.37 && !caseFailed {if failed<4 {print(size,sx,x0,rise,speed,dx,i,p,last,z)};failed+=1;caseFailed=true}
                            last=z
                            shots+=1
                        }
                    }
                }
            }
        }
    }
}
print(shots,"samples,",failed,"cases >37%",maxv,worst)

if failed>0 {exit(1)}
