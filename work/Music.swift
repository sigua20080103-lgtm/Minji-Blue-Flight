import AppKit
import ApplicationServices

// This is called only from the menu item. Communication with Music is
// asynchronous so launch, network delays and consent never block the panel.
enum Jukebox {
    static let musicID="com.apple.Music"
    static let essentials=URL(string:"https://music.apple.com/gb/playlist/newjeans-essentials/pl.e0c081843cfa4bf88da477cb338568f6")!
    static var app:URL? {NSWorkspace.shared.urlForApplication(withBundleIdentifier:musicID)}
    static var script:URL? {Bundle.main.url(forResource:"Listen",withExtension:"applescript")}

    private static func request(_ command:String, completion:@escaping (String)->Void) {
        guard let file=script else {completion("unavailable");return}
        DispatchQueue.global(qos:.userInitiated).async {
            let process=Process(), output=Pipe()
            process.executableURL=URL(fileURLWithPath:"/usr/bin/osascript")
            process.arguments=[file.path,command]
            process.standardOutput=output
            process.standardError=FileHandle.nullDevice
            var result="unavailable"
            do {
                try process.run()
                let data=output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if process.terminationStatus==0 {
                    result=String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
                }
            } catch {}
            let reply=result
            DispatchQueue.main.async {completion(reply)}
        }
    }
    static func listen(completion:@escaping (String?)->Void) {
        func offerPlaylist(_ reason:String) {
            let msg=reason=="denied" ? "未获控制权限，请在「音乐」中点播放。" :
                (reason=="empty" ? "请在「音乐」里播放，或将精选歌单加入资料库。" :
                "没能确认播放。请在「音乐」中查看精选歌单。")
            guard let app=app else {
                completion(NSWorkspace.shared.open(essentials) ? msg : "无法打开 Apple Music。")
                return
            }
            NSWorkspace.shared.open([essentials],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration()){running,_ in
                DispatchQueue.main.async {
                    if running != nil || NSWorkspace.shared.open(essentials) {completion(msg)}
                    else {completion("无法打开 Apple Music。")}
                }
            }
        }
        // Music receives its very first event after the Dock touchdown.
        // Its scripting interface can launch a closed player in the background.
        request("listen"){reply in
            if reply=="playing" {completion(nil)}
            else if reply=="unconfirmed" {completion("播放请求已发出，请在「音乐」中检查播放状态。")}
            else {offerPlaylist(reply)}
        }
    }
}

// Never prompt for Accessibility. The calibrated fallback works without it.
private enum DockProbe {
    static func musicRect() -> CGRect? {
        guard AXIsProcessTrusted(),
              let dock=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first else {return nil}
        let root=AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.12)
        func value(_ node:AXUIElement,_ key:String)->CFTypeRef? {
            var raw:CFTypeRef?
            guard AXUIElementCopyAttributeValue(node,key as CFString,&raw) == .success else {return nil}
            return raw
        }
        guard let groups=value(root,kAXChildrenAttribute) as? [AXUIElement] else {return nil}
        for group in groups {
            guard (value(group,kAXRoleAttribute) as? String)==kAXListRole,
                  let tiles=value(group,kAXChildrenAttribute) as? [AXUIElement] else {continue}
            for item in tiles {
                guard (value(item,kAXSubroleAttribute) as? String)=="AXApplicationDockItem" else {continue}
                let url=value(item,kAXURLAttribute) as? URL
                let isMusic=url?.lastPathComponent=="Music.app" ||
                    (url==nil && ["音乐","音樂","Music","ミュージック"].contains(value(item,kAXTitleAttribute) as? String ?? ""))
                guard isMusic, let pos=value(item,kAXPositionAttribute),let dim=value(item,kAXSizeAttribute),
                      CFGetTypeID(pos)==AXValueGetTypeID(),CFGetTypeID(dim)==AXValueGetTypeID() else {continue}
                var p=CGPoint.zero, s=CGSize.zero
                guard AXValueGetValue(pos as! AXValue,.cgPoint,&p),AXValueGetValue(dim as! AXValue,.cgSize,&s),
                      p.x.isFinite && p.y.isFinite && s.width>5 && s.width<500 && s.height>5 && s.height<500 else {continue}
                return CGRect(origin:p,size:s)
            }
        }
        return nil
    }
}

struct MusicLanding {
    let centre:CGPoint
    let iconSize:CGFloat
    let needsIcon:Bool
    let measured:Bool

    // The Dock reports top-left coordinates and moves a hidden tile just
    // beyond the edge. Its position along the edge is still reliable.
    static func resolve(screens:[CGRect], preferred:CGRect, edge:String, hidden:Bool,
                        iconRect:CGRect?, tile:CGFloat, index:Int?, count:Int)->MusicLanding {
        let bottom=edge != "left" && edge != "right"
        let primaryTop=screens.first?.maxY ?? preferred.maxY
        let r=iconRect.map{CGRect(x:$0.minX,y:primaryTop-$0.maxY,width:$0.width,height:$0.height)}
        let extent=bottom ? r?.width : r?.height
        let diameter=max(16,min(128,extent.map{$0-2} ?? tile))
        let pad=diameter*0.5+12
        let screen=r.flatMap { rect in
            let candidates=screens.filter { f in
                bottom ? (f.minX...f.maxX).contains(rect.midX) : (f.minY...f.maxY).contains(rect.midY)
            }
            func distance(_ f:CGRect)->CGFloat {
                if bottom {return abs(rect.midY-f.minY)}
                return abs(rect.midX-(edge=="left" ? f.minX : f.maxX))
            }
            return candidates.min(by:{distance($0)<distance($1)})
        } ?? preferred
        let length=bottom ? screen.width : screen.height
        // Reference: 3420×2214 Retina, icon #13 after Finder, 39 pt pitch.
        // Account for changed position in the pinned section and display size.
        let fraction:CGFloat=564.5/1710.0
        let slots=CGFloat((index ?? 12)-12)-CGFloat(count-19)/2
        let estimate=length*fraction+slots*min(diameter+2,length/CGFloat(max(2,count+2)))
        let along=max(pad,min(length-pad,estimate))
        let onScreen=r.map{screen.contains(CGPoint(x:$0.midX,y:$0.midY))} ?? false
        let pos:CGPoint
        if bottom {
            let x=r?.midX ?? screen.minX+along
            let y=onScreen ? (r!.midY+5) : (screen.minY+pad)
            pos=CGPoint(x:x,y:y)
        } else {
            let y=r?.midY ?? screen.maxY-along
            let x=onScreen ? r!.midX : (edge=="left" ? screen.minX+pad : screen.maxX-pad)
            pos=CGPoint(x:x,y:y)
        }
        return MusicLanding(centre:pos,iconSize:diameter,
                            needsIcon:r==nil ? (hidden || index==nil) : !onScreen,measured:r != nil)
    }

    static func current(near cursor:CGPoint)->MusicLanding? {
        let screens=NSScreen.screens
        guard let primary=screens.first else {return nil}
        let d=UserDefaults.standard.persistentDomain(forName:"com.apple.dock") ?? [:]
        let edge=d["orientation"] as? String ?? "bottom"
        let apps=d["persistent-apps"] as? [[String:Any]] ?? []
        let index=apps.firstIndex{item in
            let data=item["tile-data"] as? [String:Any]
            return data?["bundle-identifier"] as? String == Jukebox.musicID
        }
        let dockScreen=screens.first{screen in
            switch edge {
            case "left": return screen.visibleFrame.minX-screen.frame.minX>10
            case "right": return screen.frame.maxX-screen.visibleFrame.maxX>10
            default: return screen.visibleFrame.minY-screen.frame.minY>10
            }
        }
        let screen=dockScreen ?? screens.first{$0.frame.contains(cursor)} ?? primary
        let size=(d["tilesize"] as? NSNumber)?.doubleValue ?? 37
        return resolve(screens:screens.map(\.frame),preferred:screen.frame,edge:edge,
                       hidden:dockScreen==nil,iconRect:DockProbe.musicRect(),tile:size,index:index,
                       count:apps.isEmpty ? 19 : apps.count)
    }
}
