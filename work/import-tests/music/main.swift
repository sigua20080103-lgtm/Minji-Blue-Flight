import AppKit
let panel=CGRect(x:0,y:0,width:1710,height:1107)
let aux=CGRect(x:-1440,y:-250,width:1440,height:900)
func resolve(_ rect:CGRect?,edge:String="bottom",hidden:Bool=true,index:Int?=12) -> MusicLanding {
    MusicLanding.resolve(screens:[panel,aux],preferred:panel,edge:edge,hidden:hidden,
                         iconRect:rect,tile:37,index:index,count:19)
}
let screenshot=CGPoint(x:564.5,y:30.5)
let fallback=resolve(nil)
precondition(fallback.centre==screenshot && fallback.needsIcon && !fallback.measured)
let dockOffscreen=resolve(CGRect(x:545,y:1112,width:39,height:51))
precondition(dockOffscreen.centre==screenshot && dockOffscreen.needsIcon)
let dockOnscreen=resolve(CGRect(x:545,y:1056,width:39,height:51),hidden:false)
precondition(dockOnscreen.centre==screenshot && !dockOnscreen.needsIcon)
let second=resolve(CGRect(x:-800,y:1362,width:39,height:51))
precondition(aux.contains(second.centre) && second.centre.y==aux.minY+30.5 && second.needsIcon)
let moves=resolve(nil,index:14)
precondition(moves.centre.x==screenshot.x+78)
for edge in ["left","right","bottom"] {
    for order in [0,5,10,20,80] {
        let marker=resolve(nil,edge:edge,index:order)
        precondition(panel.contains(marker.centre))
    }
}
print("PASS Dock layout, screenshot calibration, hidden/visible, changed order, side and secondary displays")
