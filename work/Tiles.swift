import Foundation
import CoreGraphics
@main struct Tiles {
    static func main() throws {
        let a=(0..<24).map {capeFrame($0,false)}
        let b=(0..<24).map {capeFrame($0,true)}
        try writeCape(to:URL(fileURLWithPath:"outputs/Minji Blue Flight.cape"),arrow:a,hand:b)
        let sheet=render(1152,640){ c in
            let d=Pen(c:c)
            for n in 0..<12 {
                let x=Double(n%6)*192, y=Double(n/6)*192
                c.setFillColor(color([0x233B55,0xEFFFFA][n%2]))
                c.fill(CGRect(x:x,y:y,width:192,height:192))
                put(c,n>5 ? b[n%6*4+1] : a[n*4+1],CGRect(x:x,y:y,width:192,height:192))
            }
            for n in 0..<24 {
                let x=Double(n)*48
                c.setFillColor(color(n<12 ? 0xC3DAFF : 0x29253C))
                c.fill(CGRect(x:x,y:384,width:48,height:256))
                put(c,a[n],CGRect(x:x,y:387,width:48,height:48))
                put(c,b[n],CGRect(x:x,y:439,width:48,height:48))
            }
            for n in 0..<8 {
                let t=Double(n)*0.3
                d.scoped(Double(n)*143,490,0,0.53,0.53){d.companion(Pose(t:t,speed:n%2==0 ? 0:1,click:n%3==1 ? 0.24 : -1))}
            }
        }
        png(sheet,URL(fileURLWithPath:"work/tiles.png"))
    }
}
