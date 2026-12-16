import Foundation
import CoreGraphics
import ImageIO

let tau = 2 * Double.pi
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat((hex >> 16) & 255)/255,CGFloat((hex >> 8) & 255)/255,CGFloat(hex & 255)/255,a])!
}
func clamp(_ t:Double)->Double { max(0,min(1,t)) }
func smooth(_ t:Double)->Double { let v=clamp(t); return v*v*(3-2*v) }

func render(_ w:Int, _ h:Int, _ draw:(CGContext)->Void) -> CGImage {
    let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x:0,y:CGFloat(h)); c.scaleBy(x:1,y:-1)
    c.setLineJoin(.round); c.setLineCap(.round)
    c.interpolationQuality = .high
    draw(c)
    return c.makeImage()!
}
func put(_ c:CGContext, _ image:CGImage, _ r:CGRect) {
    c.saveGState(); c.translateBy(x:r.origin.x,y:r.maxY)
    c.scaleBy(x:1,y:-1); c.draw(image,in:CGRect(origin:.zero,size:r.size)); c.restoreGState()
}
func png(_ im:CGImage, _ url:URL) {
    let d=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(d,im,nil); precondition(CGImageDestinationFinalize(d))
}
let black=0x0A0B18, white=0xFFFFFF, skin=0xFFDEC6, coral=0xFFAD9B, azure=0x509BFF, ice=0x91DDFF, ocean=0x275AF1
struct Pen {
    let c:CGContext
    // Each segment is a line, quadratic or cubic Bézier.
    func p(_ x:Double,_ y:Double,_ segs:[Double]...)->CGPath {
        let path=CGMutablePath(); path.move(to:CGPoint(x:x,y:y))
        for s in segs {
            switch s.count {
            case 2: path.addLine(to:CGPoint(x:s[0],y:s[1]))
            case 4: path.addQuadCurve(to:CGPoint(x:s[2],y:s[3]),control:CGPoint(x:s[0],y:s[1]))
            case 6: path.addCurve(to:CGPoint(x:s[4],y:s[5]),control1:CGPoint(x:s[0],y:s[1]),control2:CGPoint(x:s[2],y:s[3]))
            default: preconditionFailure()
            }
        }
        return path
    }
    func draw(_ path:CGPath,_ fill:Int?,_ width:Double=0,_ stroke:Int=black) {
        c.beginPath(); c.addPath(path)
        if let f=fill { c.closePath(); c.setFillColor(color(f)) }
        if width>0 { c.setLineWidth(width); c.setStrokeColor(color(stroke)) }
        c.drawPath(using:fill == nil ? .stroke : width>0 ? .fillStroke : .fill)
    }
    func oval(_ x:Double,_ y:Double,_ rx:Double,_ ry:Double)->CGPath {
        CGPath(ellipseIn:CGRect(x:x-rx,y:y-ry,width:2*rx,height:2*ry),transform:nil)
    }
    func dot(_ x:Double,_ y:Double,_ r:Double,_ f:Int) { draw(oval(x,y,r,r),f) }
    func scoped(_ x:Double=0,_ y:Double=0,_ angle:Double=0,_ sx:Double=1,_ sy:Double=1,_ run:()->Void) {
        c.saveGState(); c.translateBy(x:x,y:y); c.rotate(by:angle); c.scaleBy(x:sx,y:sy)
        run(); c.restoreGState()
    }
    func clip(_ path:CGPath,_ run:()->Void) {
        c.saveGState(); c.addPath(path); c.clip(); run(); c.restoreGState()
    }
    func star(_ x:Double,_ y:Double,_ r:Double,_ f:Int,_ theta:Double=0) {
        scoped(x,y,theta,r,r) {
            let s=p(0,-1,[0.16,-0.2,0.83,0],[0.16,0.17,0,1],[-0.16,0.17,-0.83,0],[-0.16,-0.17,0,-1])
            draw(s,f,0.23,white); draw(s,f)
        }
    }
    func heart(_ x:Double,_ y:Double,_ r:Double,_ f:Int,_ theta:Double=0,_ line:Double=0.17,_ ink:Int=black) {
        scoped(x,y,theta,r,r) {
            let h=p(0,-0.49,[-0.41,-1.15,-1.09,-0.78,-0.98,-0.16],[-0.92,0.24,-0.44,0.61,0,0.93],[0.43,0.61,0.94,0.23,0.99,-0.16],[1.09,-0.78,0.42,-1.15,0,-0.49])
            draw(h,f,line,ink); draw(oval(-0.52,-0.39,0.16,0.125),white)
        }
    }
}

enum Tap: CaseIterable {
    case heart, wave, spring, spin, dance
    static let duration=0.74
}
struct Pose {
    var t:Double
    var speed:Double=0
    var click:Double = -1  // seconds elapsed from a confirmed tap
    var looking:Double=0
    var down:Bool=false
    var wink:Bool=false
    var turn:Double = -1
    var run:Double=0
    var stride:Double=0
    var waveHand:Double=0
    var sleepy:Double=0
    var roll:Double=0
    var squash:Double=0
    var cheer:Double=0
    var gestureWeight:Double=1
    var tap:Tap = .heart
    var beat:Double { tau*t/2.4 }
    var joy:Double { click<0 || tap != .heart ? 0 : gestureWeight*smooth(click/0.095) * (1-smooth((click-0.32)/0.24)) }
    var weight:Double {click<0 ? 0 : gestureWeight*smooth(click/0.107)*smooth((0.72-click)/0.16)}
    var bounce:Double {
        guard click>=0 else {return 0}
        switch tap {
        case .heart: return gestureWeight*(-9*sin(min(1,click/0.38)*Double.pi)+3*sin(min(1,click/0.14)*tau))
        case .spring:
            // Two parabolic hops with a small compression on contact.
            let q=click<0.39 ? clamp((click-0.07)/0.32) : clamp((click-0.39)/0.25)
            return weight*(7-(click<0.39 ? 23:15)*4*q*(1-q))
        case .wave: return -8*weight
        case .spin: return -6*weight
        case .dance: return -9*weight*pow(sin(3*Double.pi*click/0.72),2)
        }
    }
    func performingTap()->Pose {
        guard click>=0, click<Tap.duration else {return self}
        var p=self
        let e=weight
        switch tap {
        case .heart: break
        case .wave:
            p.waveHand=e
            p.wink=click>0.15 && click<0.41 && e>0.5
            p.roll += 0.16*e*sin(click*11)
        case .spring:
            p.stride=click*16
            p.run=0.58*e
            p.squash=e*(1.15*cos(tau*(click-0.07)/0.31)-0.06)
            p.cheer=e
        case .spin:
            p.roll += tau*smooth((click-0.075)/0.57)
            p.squash=0.53*e*cos(tau*click/0.62)
            p.wink=click>0.42 && click<0.59
            p.cheer=e
        case .dance:
            let tick=3*Double.pi*click/0.72
            p.run=0.94*e
            p.stride=tick
            p.roll += 0.29*e*sin(tick)
            p.waveHand=0.78*e*pow(sin(tick),2)
        }
        return p
    }
    var blink:Double {
        let local=t.truncatingRemainder(dividingBy:4.8)
        let distance=min(abs(local-1.60),abs(local-4.20))
        return 1-smooth((distance-0.014)/0.083)
    }
}

extension Pen {
    // Local origin is the centre of the face. The gesture, kick and hair each
    // use a different pivot and lag so the drawing stays legible at cursor size.
    func heroine(_ pose:Pose, border:Bool=true, faceOnly:Bool=false) {
        let u=pose.beat, v=pose.speed*abs(pose.turn), love=pose.joy
        let turn=abs(pose.turn), run=pose.run, stride=sin(pose.stride)
        let hello=pose.waveHand, nap=pose.sleepy
        let drift=sin(u), sway=cos(u)
        let tilt = (-0.11*turn - 0.12*v + 0.044*drift + 0.19*love) + 0.21*hello - nap*(0.23+0.06*drift)
        let lean = -0.38*turn - 0.72*v + 0.078*cos(u-0.45) + 0.26*love + 0.29*run + 0.31*hello + 0.16*nap
        let wave = 5*sin(u-0.85) + v*4*sin(u*2-1)
        let lift = v*66 + 4*sway + 8*run*abs(stride)
        let head = oval(0,0,71,59)
        let hair=p(-71,-2,[-68,-59,-30,-62,1,-57],[49,-63,72,-25,76,-1],
                   [82,28-lift*0.37,86+v*34,66-lift,105+v*30,67-lift+wave],
                   [95+v*25,89-lift+wave,69+v*30,95-lift*0.86,51+v*33,84-lift*0.68],
                   [36+v*25,89-lift*0.62,12,85-lift*0.46,3,79-lift*0.38],
                   [-20,94-lift*0.32,-58+v*30,94-lift*0.49,-74+v*26,76-lift*0.53-wave*0.48],
                   [-64+v*12,68-lift*0.46,-78,31,-71,-2])
        let sprout=p(-2,-54,[-9,-63,-12,-67,-21,-71],[-13,-72,-5,-69,1,-64],
                     [6,-69,15,-70+drift*2,22,-69+drift*2],[15,-67,9,-62,5,-54])
        for halo in (border ? [true,false] : [false]) {
            func limb(_ path:CGPath,_ f:Int,_ w:Double=5.5) {
                if halo { draw(path,white,w+7.6,white) } else { draw(path,f,w) }
            }
            limb(hair,0x111325,6)
            if !halo {
                clip(hair) {
                    draw(p(70,1,[84,54-lift*0.43,92+v*36,72-lift+wave,112+v*28,68-lift+wave],[88+v*22,86-lift,76,77-lift*0.55,66,68-lift*0.5],[74,81-lift*0.34,80,84-lift*0.42],[53,77-lift*0.42,51,40,70,1]),0x2D3254)
                    draw(p(-67,21,[-68,51,-64,78-lift*0.51,-82+v*23,78-lift*0.55-wave*0.48],[-62,85-lift*0.53,-53,76-lift*0.36,-51,67-lift*0.31]),0x303553)
                }
            }
            if !faceOnly {
                scoped(0,32,lean) {
                    // Both shoes rotate with the legs, independent of the skirt.
                    for s:Double in [1,-1] {
                        let restingKick = (s>0 ? -0.42 : 0.13) + 0.145*sin(2*u+s*1.48) - v*0.19 + s*0.13*love
                        let kick = restingKick*(1-run) + run*(s*0.96*stride-0.09)
                        scoped(13*s,60,kick) {
                            // The plush has white stockings and white toes showing
                            // through black Mary Jane straps. Keep both areas distinct.
                            let sock=p(-12,0,[-14,15,-12,34,-6,40],[1,48,14,41,14,28],[14,16,12,2])
                            limb(sock,white,5.1)
                            if !halo {
                                clip(sock) {
                                    draw(p(-17,23,[-2,26.6,17,23],[20,55],[-20,55]),black)
                                    draw(p(-6.1,28.1,[1,29.6,9.3,28.1],[8.9,41,-4.8,42,-6.1,28.1]),white)
                                }
                            }
                        }
                    }
                    for s:Double in [-1,1] {
                        let rest = s<0 ? 1.29+0.17*v+0.10*drift : -0.89+0.40*v+0.22*sin(u+1.5)
                        let armSwing = rest*(1-run) + run*(-s*0.82 - 0.87*s*stride)
                        let reach = s<0 ? armSwing*(1-hello)+hello*(1.97+0.44*sin(pose.t*18)) : armSwing
                        let armSize=s<0 ? 1-smooth(hello/0.65) : 1
                        if armSize<0.01 { continue }
                        scoped(19*s,29,reach*(1-love),armSize,armSize) {
                            let arm=p(-10,-2,[-14,10,-13,23,-4,27],[8,33,16,16,10,-2],[4,-10,-5,-10,-10,-2])
                            limb(arm,skin,5.1)
                        }
                    }
                    let dress=p(-18,19,[-25,36,-27,49,-37,62],[-19,74,15,75,37,62],[26,48,24,34,18,19])
                    limb(dress,azure,5.5)
                    if !halo {
                        clip(dress) {
                            draw(p(-43,56,[-4,72,25,62,25,18],[41,19],[44,79],[-42,79]),ocean)
                            draw(p(-30,35,[-9,42,15,42,31,35],[34,49],[15,56,-15,56,-34,49]),black)
                            draw(p(-24,55,[-14,59,2,60]),nil,3,ice)
                        }
                    }
                    if love>0.05 && !halo {
                        let sc=love*(1+0.08*sin(24*pose.click))
                        heart(0,50,19*sc,0xFF689A,-0.06,0.23)
                        for s:Double in [-1,1] {draw(oval(20*s,48,9*love,10*love),skin,4.1*love)}
                    }
                }
            }
            scoped(0,0,tilt) {
                limb(sprout,black,3.6)
                limb(head,skin,6.5)
                if halo {return}
                clip(head) {
                    draw(p(-75,-11,[-65,62,33,67,64,20],[76,8],[76,63],[-75,63]),0xFFBCAC)
                    for s:Double in [-1,1] {
                        let shut = max(nap,pose.blink, s>0 ? max(love,pose.wink ? 1:0) : 0)
                        let x=s*34.0
                        draw(oval(x*1.17,31.5,8.3,3.7),0xFF978D)
                        if shut>0.81 {
                            let cy=nap>0.5 ? 20.0 : -10.0
                            draw(p(x-21,6,[x-9,cy,x+9,cy-1,x+20,5]),nil,6)
                            if s>0 { draw(p(x+13,0,[x+23,-5]),nil,4) }
                        } else {
                            scoped(x,1.3,0,0.965,0.952*(1-0.89*shut)) {
                                let eye=oval(0,0,31.3,31.8)
                                draw(eye,0x83CDFF,3.5)
                                clip(eye) {
                                    let dx = -3.4*s + pose.looking*3.0 - 1.8
                                    draw(oval(dx,-1,28,30.7),0x487BFF)
                                    draw(oval(dx,3,26,26),0x70C5FF)
                                    draw(oval(dx-s*1.6,-1.6,21.8,25.2),black)
                                    // One inward-facing oval highlight per eye, as on the plush.
                                    draw(oval(dx-s*7.0,-4.8,8.6,10.1),white)
                                }
                            }
                        }
                    }
                    // Flat brows and a small, off-centre smile match the blue plush.
                    draw(p(-48,-29,[-31,-33,-14,-30]),nil,6.4)
                    draw(p(15,-30,[32,-32-4*love,48,-29-4*love]),nil,6.4)
                    if nap>0.55 {
                        draw(oval(1,32,4,4+1.7*drift),black)
                    } else if love>0.42 || hello>0.60 {
                        draw(p(-8,30,[0,34,10,28],[10,43,-7,46,-8,30]),0xFF7894,3.2)
                    } else {
                        draw(p(-7,32,[1,37,9,28]),nil,3.8)
                    }
                    draw(p(-73,-15,[-48,-27,-21,-38,0,-52],[22,-39,52,-26,74,-15],[79,-68],[-78,-66]),0x141426,4.6)
                    draw(p(-59,-23,[-45,-52,-11,-56],[-16,-53,-19,-50],[-29,-47,-39,-40],[-38,-44],[-47,-39,-59,-23]),0x3C4164)
                    draw(p(11,-54,[45,-51,60,-24],[39,-40,17,-48],[21,-48]),0x343A5A)
                }
                draw(head,nil,6.5)
            }
            if hello>0.01 {
                let angle=1.18+hello*(0.83+0.45*sin(15.4*pose.t))
                scoped(-21,63,angle,hello,hello) {
                    let mitt=p(-9,-4,[-17,19,-16,38,-3,41],[12,46,15,29,11,0],[5,-7,-1,-8,-9,-4])
                    limb(mitt,skin,5.2)
                }
            }
        }
    }
}

extension Pen {
    // A 272-unit clear tile. Leave the region by the arrow tip completely free.
    func companion(_ raw:Pose, effects:Bool=true, custom:CGImage?=nil) {
        var pose=raw
        if custom==nil {pose=raw.performingTap()} else {pose.tap = .heart}
        let sign:Double=pose.turn>0 ? -1 : 1
        let factor=1-0.16*abs(sin(2*pose.roll))
        scoped(136,136,pose.roll,sign*factor*(1+pose.squash*0.09),factor*(1-pose.squash*0.13)) {
            scoped(-136,-136){ oriented(pose,effects:effects,custom:custom) }
        }
    }
    private func oriented(_ pose:Pose, effects:Bool, custom:CGImage?) {
        let v=pose.speed*abs(pose.turn), t=pose.t, u=pose.beat
        let a=pose.click
        let x=135 - 30*abs(pose.turn) + 2*sin(u-0.67) - 5*v + 20*pose.run
        let bob=(1-pose.run)*5.0*sin(u) + 7*pose.run*pow(abs(sin(pose.stride)),2)
        let y=102 + bob + pose.bounce + 10*v + 6*pose.sleepy
        if effects && v>0.03 {
            scoped {
                c.setAlpha(0.94*smooth(v))
                for i in 0..<3 {
                    let ph=(t*2.1+Double(i)*0.35).truncatingRemainder(dividingBy:1)
                    let l=14+19*v+8*cos(ph*tau)
                    let xx=x+92+11*ph-Double(i)*10, yy=y+54+17*Double(i)
                    let line=p(xx,yy,[xx+l,yy+0.30*l])
                    draw(line,nil,10,white); draw(line,nil,5.5,[0x56CEEF,0x5579FF,0xF280CB][i])
                }
            }
        }
        scoped(x,y) {
            if let im=custom {
                let w=Double(im.width), h=Double(im.height), k=184/max(w,h)
                scoped(26,30,-0.13*v+0.039*sin(u),1+pose.joy*0.08,1+pose.joy*0.08) {
                    put(c,im,CGRect(x:-w*k/2,y:-h*k/2,width:w*k,height:h*k))
                }
            } else {
                heroine(pose)
            }
        }
        if effects {
            let twinkle=sin(2*u-0.6)
            star(209+2*drift(t),60+4*sin(u),11+3*twinkle,0x578AFF,0.16)
            star(235,43+4*sin(u+0.4),6-2*twinkle,0xFF91BF,0.12)
            if v<0.96 { star(34+3*drift(t),208+4*cos(u),8+2*cos(2*u),0x4BA7FF,-0.12) }
            if pose.cheer>0 {
                for i in 0..<4 {
                    let q=t*2.9+Double(i)*Double.pi/2
                    star(136+108*cos(q),126+93*sin(q),pose.cheer*(9+3*sin(2*q)),[0xFF80AA,0x488BFF,0xFFCF4E,0x54CEF4][i],q*0.25)
                }
            }
            if a>=0 && a<0.72 && pose.tap == .heart {
                let q=clamp(a/0.72)
                scoped {
                    c.setAlpha(pose.gestureWeight*(1-smooth((q-0.61)/0.39)))
                    let s=smooth(q/0.22)
                    if s>0.01 {
                        heart(194+32*q,93-69*q,19*s,0xFF6D9F,0.24,0.20,white)
                        heart(38-13*q,75-52*q,12*s,0x538FFF,-0.33,0.26,white)
                        star(210+32*q,111-39*q,10*s,0xFFCB4F,0.06+q*0.4)
                    }
                }
            }
            if pose.weight>0.01 && pose.tap == .dance {
                for i in 0...1 {
                    let q=clamp((a-0.09*Double(i))/0.62)
                    let f=i==0 ? 0x4975FF : 0xFF669E
                    let scale=pose.weight*(0.85+0.25*sin(Double.pi*q))*smooth(q/0.18)
                    if scale<0.03 {continue}
                    scoped(i==0 ? 209+14*q : 35-8*q, (i==0 ? 125.0 : 199.0)-69*q, 0.14+0.35*sin(q*tau),scale,scale) {
                        let note=p(3,1,[3,-27],[18,-22],[18,-14],[9,-17],[9,3],
                                   [9,15,-13,15,-11,5],[-10,1,-4,-2,3,1])
                        draw(note,f,5,white); draw(note,f)
                    }
                }
            } else if pose.weight>0.01 && pose.tap == .wave {
                star(29,104-64*a,15*pose.weight,0xFFBC38,0.23+a)
                star(53,64-49*a,9*pose.weight,0xFF81C0,-0.47+a)
            }
        }
        if pose.sleepy>0.01 {
            for i in 0..<2 {
                let a=(t*0.72+0.5*Double(i)).truncatingRemainder(dividingBy:1)
                let dx=pose.turn>0 ? 61-18*a : 214+18*a
                let scale=0.6+0.75*a
                scoped(dx,87-58*a,0.08,scale,scale) {
                    c.setAlpha(pose.sleepy*sin(a*Double.pi))
                    let z=p(-8,-8,[8,-8],[-8,8],[8,8])
                    draw(z,nil,9,white);draw(z,nil,5,0x3969E8)
                }
            }
        }
    }
    private func drift(_ t:Double)->Double {cos(t*tau/2.4)}
    func arrow() {
        let shape=p(1.65,1.55,[2.26,17.54],[6.4,13.42],[9.34,19.51],[12.48,17.97],[9.47,11.95],[15.58,11.55])
        draw(shape,0x000000,1.65,white)
    }
    func hand() {
        let shape=p(6.12,10.8,[6.12,4.01],[6.15,0.73,9.82,0.73,9.82,4.01],[9.82,8.09],
                    [10.3,6.98,12.5,6.97,12.92,8.85],[13.38,8.03,15.7,8.0,15.79,10],
                    [16.8,9.03,18.6,10.06,18.48,11.8],[18.34,16.4,16.99,17.14,16.66,19.66],
                    [7.63,19.66],[7.35,17.51,4.67,15.62,2.6,12.89],
                    [0.68,10.27,3.26,8.33,6.12,10.8])
        draw(shape,white,3.15,white); draw(shape,white,1.72,black)
        draw(p(7.6,18,[16.7,18],[16.32,21.61],[8.13,21.61]),white,1.55)
        heart(11.77,13.1,3.23,0x000000,0,0)
    }
    func systemPointer(_ hand:Bool) {
        if hand {self.hand()} else {arrow()}
    }
}

func capeFrame(_ i:Int, _ isLink:Bool)->CGImage {
    render(192,192){ c in
        c.scaleBy(x:4,y:4)
        let d=Pen(c:c)
        let t=Double(i)/10, phase=t*tau/2.4
        let pose=Pose(t:t,speed:isLink ? 0.03:0.37,click:isLink ? t-0.36 : -1,looking:-0.72)
        let lift=pose.bounce*0.125+sin(phase)*0.93
        d.scoped(isLink ? 29.65 : 26.8,24.65+lift,0,0.155,0.155){ d.heroine(pose) }
        if isLink { d.heart(40.6+sin(phase),11.5+0.95*cos(phase),3.9+0.46*sin(phase),0xFF6D9F,0.23,0.38,white) }
        else { d.star(41.1,13.7,2.5+0.55*sin(2*phase),azure,0.16) }
        d.scoped(0.35,0.4) { d.systemPointer(isLink) }
    }
}
