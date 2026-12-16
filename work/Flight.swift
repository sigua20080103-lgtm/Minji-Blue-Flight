import AppKit
import UniformTypeIdentifiers
import QuartzCore

final class HoverPanel:NSPanel {
    let picture = CALayer()
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
    init() {
        super.init(contentRect:NSRect(x:0,y:0,width:64,height:64),
                   styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isOpaque=false; backgroundColor = .clear; hasShadow=false
        ignoresMouseEvents=true; hidesOnDeactivate=false; isFloatingPanel=true
        isReleasedWhenClosed=false; isMovable=false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
        animationBehavior = .none
        let view=NSView(frame:contentRect(forFrameRect:frame))
        view.wantsLayer=true
        view.layer?.backgroundColor=NSColor.clear.cgColor
        picture.frame=view.bounds
        picture.autoresizingMask=[.layerWidthSizable,.layerHeightSizable]
        picture.contentsGravity = .resizeAspect
        view.layer?.addSublayer(picture)
        contentView=view
    }
    override func constrainFrameRect(_ frameRect:NSRect, to screen:NSScreen?) ->NSRect { frameRect }
}

// A noninteractive Music icon is shown only while the real Dock is hidden.
// Keep it below the companion, above normal windows, and fade it on return.
private final class DockMarker {
    private let window=HoverPanel()
    private let destination:MusicLanding
    private let image:CGImage?
    init(_ landing:MusicLanding) {
        destination=landing
        if landing.needsIcon, let url=Jukebox.app {
            let icon=NSWorkspace.shared.icon(forFile:url.path)
            var rect=CGRect(x:0,y:0,width:128,height:128)
            image=icon.cgImage(forProposedRect:&rect,context:nil,hints:nil)
        } else {image=nil}
        window.level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue-1)
        let side=ceil(landing.iconSize*2.25)
        window.setFrame(CGRect(x:landing.centre.x-side/2,y:landing.centre.y-side/2,
                               width:side,height:side),display:false)
    }
    func paint(_ trip:MusicTrip,at t:Double) {
        let opacity=smooth((t-trip.start)/0.19)*smooth((trip.departure+0.39-t)/0.30)
        let progress=clamp((t-trip.contact)/0.49)
        if opacity<0.005 || (image==nil && (progress<=0 || progress>=1)) {
            hide();return
        }
        let side=window.frame.width
        let n=Int(side*2), half=side*0.5
        let tile=render(n,n){c in
            c.scaleBy(x:2,y:2)
            let pen=Pen(c:c)
            let s=destination.iconSize
            if let icon=image {
                let pulse=sin(Double.pi*progress)
                let d=s*(0.76+0.24*opacity+0.16*pulse)
                c.saveGState()
                c.setShadow(offset:CGSize(width:0,height:-2),blur:5,color:color(0x292141,0.34))
                put(c,icon,CGRect(x:half-d/2,y:half-d/2,width:d,height:d))
                c.restoreGState()
            }
            if progress>0 && progress<1 {
                let r=s*(0.42+0.48*smooth(progress))
                c.setAlpha(sin(Double.pi*progress))
                pen.draw(pen.oval(half,half,r,r),nil,3,white)
                pen.draw(pen.oval(half,half,r,r),nil,1.6,0x669FFF)
                for i in 0..<3 {
                    let a=Double.pi*(1.15+0.335*Double(i))
                    pen.star(half+(r+3)*cos(a),half+(r+3)*sin(a),s*0.116,
                             i==1 ? 0xFF8BAD : 0x84C7FF,0.26)
                }
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        window.picture.contentsScale=2;window.picture.contents=tile
        CATransaction.commit()
        window.alphaValue=opacity
        if !window.isVisible {window.orderFrontRegardless()}
    }
    func hide() {if window.isVisible {window.orderOut(nil)}}
}

final class FlightController:NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var icon:NSStatusItem!
    private var panel:HoverPanel!
    private var clock:Timer?
    private var running = true
    private var choosing=false
    private var openedMenu=false
    private var sprite:UserSprite?
    private var motion=Motion()
    private var director=PlayDirector()
    private var trip:MusicTrip?
    private var musicBusy=false
    private var marker:DockMarker?
    private var dockCheck:Bool {checkMode && CommandLine.arguments.contains("--dock-test")}
    private var testCues=0
    private var testContact=false
    private var sentPlayback=false
    private var musicMessage:String?
    private var surprises=true
    private var visibleAreas:[CGRect]=[]
    private var lastScreen:CGRect?
    private var onStage=false
    private let prefs=UserDefaults.standard
    private let sizes=[42.0,58.0,78.0,104.0]
    private var sizeIndex=1
    private var effects=true
    private var hide=false
    private var start=0.0
    private var painted = -1.0
    private var lastShowTime = -1.0
    private var lastFrame = NSRect.zero
    private var screenCache:[CGRect]=[]
    private var checkMode:Bool { CommandLine.arguments.contains("--smoke-test") }
    private var paints=0, positions=0
    private var lastScale:Double=2
    private var pausedBySleep=false
    func applicationDidFinishLaunching(_ notification:Notification) {
        NSApp.setActivationPolicy(.accessory)
        start=ProcessInfo.processInfo.systemUptime
        if !checkMode {
            sizeIndex=min(sizes.count-1,max(0,prefs.object(forKey:"size") as? Int ?? 1))
            effects = !prefs.bool(forKey:"simple")
            hide = prefs.bool(forKey:"hideIdle")
            surprises = !prefs.bool(forKey:"disableShows")
            if let address=prefs.string(forKey:"custom") {
                sprite=try? UserSprite(url:URL(fileURLWithPath:address))
            }
        }
        panel=HoverPanel()
        icon=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        let menu=NSMenu(title:"Minji · Blue Flight")
        menu.delegate=self; menu.autoenablesItems=false
        icon.menu=menu
        refreshIcon(); refreshMenu(); updateScreens()
        NotificationCenter.default.addObserver(self,selector:#selector(updateScreens),
            name:NSApplication.didChangeScreenParametersNotification,object:nil)
        let hub=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            hub.addObserver(self,selector:#selector(sleepNow),name:name,object:nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification] {
            hub.addObserver(self,selector:#selector(wakeNow),name:name,object:nil)
        }
        resumeClock()
        if dockCheck {
            let menu=icon.menu!
            menu.performActionForItem(at:menu.indexOfItem(withTitle:"聆听一些njs"))
            DispatchQueue.main.asyncAfter(deadline:.now()+3.7) {
                let ok=self.testCues==1 && self.testContact && self.trip==nil && self.marker==nil && self.panel.isVisible
                print("Dock simulation",ok ? "PASS" : "FAIL","cues",self.testCues,"visible contact",self.testContact,"returned",self.trip==nil)
                fflush(stdout)
                if !ok {exit(4)}
                self.quit()
            }
        } else if checkMode { performCheck() }
    }
    @objc private func updateScreens(){
        screenCache=NSScreen.screens.map(\.frame)
        visibleAreas=NSScreen.screens.map(\.visibleFrame)
        if lastScreen != nil {director.reset(at:ProcessInfo.processInfo.systemUptime-start)}
        lastScreen=nil
        lastScale=max(2,NSScreen.screens.map(\.backingScaleFactor).max() ?? 2)
        motion=Motion()
    }
    @objc private func sleepNow(){pausedBySleep=true; suspendClock()}
    @objc private func wakeNow(){pausedBySleep=false; updateScreens(); resumeClock()}
    private func suspendClock() {
        if trip != nil && !sentPlayback {musicBusy=false}
        marker?.hide();marker=nil;trip=nil
        director.reset(at:ProcessInfo.processInfo.systemUptime-start)
        clock?.invalidate(); clock=nil
        panel.orderOut(nil)
    }
    private func resumeClock() {
        if clock != nil || pausedBySleep || !running || choosing || openedMenu {return}
        motion=Motion(); painted = -1
        tick()
        let timer=Timer(timeInterval:1/60,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        timer.tolerance=0.002
        RunLoop.main.add(timer,forMode:.common)
        clock=timer
    }
    @objc private func tick() {
        let t=ProcessInfo.processInfo.systemUptime-start
        var cursor=NSEvent.mouseLocation
        let count:UInt32? = checkMode ? nil : CGEventSource.counterForEventType(.combinedSessionState, eventType:.leftMouseDown)
        let buttons=NSEvent.pressedMouseButtons & 3
        var held=buttons != 0
        var left=buttons == 1
        if checkMode {
            if let r=screenCache.first {cursor=CGPoint(x:r.midX+65*cos(4.2*t),y:r.midY+30*sin(6*t))}
            if dockCheck, let r=screenCache.first {cursor=CGPoint(x:r.midX+300,y:r.maxY-245)}
            held = !dockCheck && t>0.38 && t<0.55
            left=held
        }
        guard let area=screenCache.first(where: {NSMouseInRect(cursor,$0,false)}) ?? NSScreen.main?.frame else {return}
        let size=sizes[sizeIndex]
        motion.step(cursor,area:area,size:size,at:t,down:held,hide:hide,hold:director.holdsOrientation(at:cursor,down:held),left:left,leftCount:count)
        if let old=lastScreen,old != area { director.reset(at:t) }
        lastScreen=area
        let stage=screenCache.firstIndex(of:area).map {visibleAreas[$0]} ?? area
        var frame=director.sample(t:t,cursor:cursor,area:stage,size:size,motion:&motion,down:held,
                                  enabled:surprises && sprite==nil && !checkMode && trip==nil && !musicBusy,hide:hide)
        if let journey=trip {
            marker?.paint(journey,at:t)
            if !sentPlayback && t>=journey.arrival {
                sentPlayback=true
                if checkMode {
                    testCues+=1
                    let location=panel.frame
                    testContact=panel.isVisible && panel.alphaValue>0.25 &&
                        hypot(location.midX-journey.target.x,location.midY-journey.target.y)<1
                    print("Simulated cue after contact",t-journey.contact,"s, previous panel",location.midX,location.midY)
                    musicBusy=false
                } else {
                    Jukebox.listen { [weak self] message in
                        self?.musicBusy=false; self?.musicMessage=message
                        self?.icon.button?.toolTip=message ?? "Minji · Blue Flight"
                    }
                }
            }
            if t>=journey.end {
                marker?.hide();marker=nil;trip=nil
                director.rest(after:t,at:cursor)
            } else {
                frame=journey.sample(t,live:frame)
            }
        }
        if frame.opacity<0.005 {
            if panel.isVisible {panel.orderOut(nil)}
            return
        }
        if frame.onStage {lastShowTime=t}
        let pt=frame.centre
        let scale=lastScale
        let rect=NSRect(x:round((pt.x-size/2)*scale)/scale,y:round((pt.y-size/2)*scale)/scale,width:size,height:size)
        if rect != lastFrame {
            if rect.size == lastFrame.size { panel.setFrameOrigin(rect.origin) }
            else { panel.setFrame(rect,display:false) }
            lastFrame=rect
            positions+=1
        }
        if panel.alphaValue != frame.opacity { panel.alphaValue=frame.opacity }
        let action=motion.sinceClick
        let turning = abs(motion.turn)<0.999
        let fast = frame.onStage || turning || t-lastShowTime<0.32 || motion.flight>0.08 || action>=0
        let interval = fast ? 1/70.0 : (sprite==nil ? 1/19.0 : 1/32.0)
        if t-painted>=interval || !panel.isVisible || onStage != frame.onStage {
            onStage=frame.onStage
            let model=frame.pose
            let pixels=Int(lastScale*size)
            let tile=render(pixels,pixels){ ctx in
                ctx.scaleBy(x:Double(pixels)/272,y:Double(pixels)/272)
                if frame.scale != 1 {
                    ctx.translateBy(x:136,y:136)
                    ctx.scaleBy(x:frame.scale,y:frame.scale)
                    ctx.translateBy(x:-136,y:-136)
                }
                Pen(c:ctx).companion(model,effects:effects,custom:sprite?.image(at:t))
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            panel.picture.contentsScale=lastScale
            panel.picture.contents=tile
            CATransaction.commit()
            painted=t
            paints+=1
        }
        if !panel.isVisible {panel.orderFrontRegardless()}
    }
    private func refreshIcon() {
        guard let button=icon.button else {return}
        let art=render(80,72) { c in
            let d=Pen(c:c)
            d.heart(39,36,30,0x448AFF,-0.16,0.145,white)
            d.star(64,16,12,0x8BEAFF,0.1)
        }
        let image=NSImage(cgImage:art,size:NSSize(width:21,height:19))
        button.image=image
        button.appearsDisabled = !running
        button.toolTip=running ? "Minji · Blue Flight" : "Minji · 已暂停"
        button.setAccessibilityLabel("Minji · Blue Flight")
    }
    private func add(_ title:String, _ sel:Selector?, _ key:String="", menu:NSMenu?=nil, check:Bool=false, tag:Int=0) -> NSMenuItem {
        let item=NSMenuItem(title:title,action:sel,keyEquivalent:key)
        item.target=self; item.state = check ? .on : .off
        item.tag=tag
        (menu ?? icon.menu!).addItem(item)
        return item
    }
    private func refreshMenu() {
        let menu=icon.menu!
        menu.removeAllItems()
        let title=add(sprite==nil ? "Minji · Blue Flight" : "Blue Flight · 自选图片",nil)
        title.isEnabled=false
        menu.addItem(.separator())
        _=add(running ? "暂停跟随" : "继续跟随", #selector(toggle),"p")
        let list=NSMenu(title:"大小"); list.autoenablesItems=false
        let size=add("角色大小",nil)
        size.submenu=list
        for (i,label) in ["小号","标准","大号","超大"].enumerated() {
            _=add("\(label)    \(Int(sizes[i])) pt",#selector(resize(_:)),menu:list,check:i==sizeIndex,tag:i)
        }
        _=add("星光与爱心",#selector(toggleEffects),check:effects)
        _=add("静止 3 秒后隐藏",#selector(toggleHide),check:hide)
        if sprite==nil {
            menu.addItem(.separator())
            let shows=add("随机小动作",#selector(toggleShows),check:surprises && !hide)
            shows.toolTip=hide ? "开启随机动作会关闭静止隐藏" : "移动后停下约 1 秒开始表演。原地点击或表演结束后休息 8～14 秒。"
            let choices=NSMenu(title:"表演一次")
            choices.autoenablesItems=false
            add("表演一次",nil).submenu=choices
            for kind in Stunt.allCases {
                _=add(kind.label,#selector(playOnce(_:)),menu:choices,tag:kind.rawValue)
            }
            let listen=add("聆听一些njs",#selector(listenToNewJeans))
            listen.image=NSImage(systemSymbolName:"music.note",accessibilityDescription:nil)
            listen.isEnabled = !musicBusy
            listen.toolTip=musicMessage ?? "飞到程序坞的「音乐」图标上，再播放 NewJeans"
            if let hint=musicMessage {add(hint,nil).isEnabled=false}
        }
        menu.addItem(.separator())
        _=add("换成本地图片或动图…",#selector(chooseSprite),"o")
        if sprite != nil { _=add("换回 Minji",#selector(resetSprite)) }
        menu.addItem(.separator())
        let name=Login.pending ? "登录时启动（等待系统允许）" : "登录时启动"
        _=add(name,#selector(toggleLogin),check:Login.enabled)
        _=add("退出 Minji",#selector(quit),"q")
    }
    func menuWillOpen(_ menu:NSMenu) {
        openedMenu=true
        suspendClock()
    }
    func menuNeedsUpdate(_ menu:NSMenu) { refreshMenu() }
    func menuDidClose(_ menu:NSMenu) {
        openedMenu=false
        DispatchQueue.main.async { self.resumeClock() }
    }
    @objc private func toggle() {
        running.toggle()
        if running {resumeClock()} else {suspendClock()}
        refreshIcon()
    }
    @objc private func resize(_ item:NSMenuItem) {
        sizeIndex=item.tag
        if !checkMode {prefs.set(sizeIndex,forKey:"size")}
        motion=Motion(); painted = -1
    }
    @objc private func toggleEffects() {
        effects.toggle()
        if !checkMode {prefs.set(!effects,forKey:"simple")}
    }
    @objc private func toggleShows() {
        surprises = hide || !surprises
        if hide && surprises {toggleHide()}
        if !checkMode {prefs.set(!surprises,forKey:"disableShows")}
    }
    @objc private func playOnce(_ item:NSMenuItem) {
        guard let kind=Stunt(rawValue:item.tag) else {return}
        if !running {running=true;refreshIcon()}
        DispatchQueue.main.async {
            self.resumeClock()
            self.director.request(kind)
        }
    }
    @objc private func listenToNewJeans() {
        guard (!checkMode || dockCheck) && !musicBusy else {return}
        musicBusy=true; musicMessage=nil
        if !running {running=true;refreshIcon()}
        DispatchQueue.main.async { [weak self] in
            guard let self=self else {return}
            self.resumeClock()
            guard self.running && self.clock != nil && self.sprite==nil,
                  let landing=MusicLanding.current(near:self.motion.centre) else {
                self.musicBusy=false;return
            }
            let bounds=self.screenCache.reduce(CGRect.null){$0.union($1)}
            self.sentPlayback=false
            self.marker=DockMarker(landing)
            if self.dockCheck {print("Music tile",landing.centre,"measured",landing.measured,"temporary icon",landing.needsIcon)}
            let now=ProcessInfo.processInfo.systemUptime-self.start
            self.director.reset(at:now)
            self.trip=MusicTrip(start:now,origin:self.motion.centre,target:landing.centre,
                                initialTurn:self.motion.turn,bounds:bounds,size:self.sizes[self.sizeIndex])
        }
    }
    @objc private func toggleHide() {
        hide.toggle()
        if !checkMode {prefs.set(hide,forKey:"hideIdle")}
        motion=Motion()
    }
    @objc private func resetSprite() {
        if !checkMode {prefs.removeObject(forKey:"custom")}
        sprite=nil; painted = -1
    }
    @objc private func chooseSprite() {
        choosing=true; suspendClock()
        DispatchQueue.main.async {
            defer {self.choosing=false;self.resumeClock()}
            NSApp.activate(ignoringOtherApps:true)
            let panel=NSOpenPanel()
            panel.allowedContentTypes=[.png,.gif,.jpeg,.webP]
            panel.allowsMultipleSelection=false; panel.canChooseDirectories=false
            panel.title="选择本地图片或动图"
            panel.message="会记住这张图片的位置。透明背景的 PNG 或 GIF 效果最好。"
            panel.prompt="使用"
            guard panel.runModal() == .OK, let url=panel.url else {return}
            do {
                self.sprite=try UserSprite(url:url)
                self.prefs.set(url.path,forKey:"custom")
                self.painted = -1
                if !self.running {self.toggle()}
            } catch {
                let alert=NSAlert(); alert.messageText="未更换图片"
                alert.informativeText=error.localizedDescription
                alert.alertStyle = .warning;alert.runModal()
            }
        }
    }
    @objc private func toggleLogin() {
        guard !checkMode else {return}
        do {try Login.set(!Login.enabled)}
        catch {
            let alert=NSAlert();alert.alertStyle = .warning
            alert.messageText="登录项设置未生效";alert.informativeText=error.localizedDescription
            NSApp.activate(ignoringOtherApps:true);alert.runModal()
        }
    }
    @objc private func quit() {
        suspendClock()
        NSApp.terminate(nil)
    }
    func applicationWillTerminate(_ notification:Notification) {
        clock?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
    private func performCheck() {
        DispatchQueue.main.asyncAfter(deadline:.now()+1.18) {
            var ok=self.panel.isVisible && self.panel.ignoresMouseEvents && !self.panel.canBecomeKey
            ok = ok && self.panel.picture.contents != nil && self.paints>5 && self.positions>8
            let details="frames=\(self.paints), positions=\(self.positions), menu=\(self.icon.menu?.numberOfItems ?? 0), visible=\(self.panel.isVisible), clickThrough=\(self.panel.ignoresMouseEvents)"
            self.toggle(); ok = ok && !self.panel.isVisible && self.clock==nil
            self.toggle(); ok = ok && self.panel.isVisible
            self.menuWillOpen(self.icon.menu!)
            self.menuNeedsUpdate(self.icon.menu!)
            ok = ok && !self.panel.isVisible && self.icon.menu?.items.count == 15 && self.icon.menu?.item(at:8)?.submenu?.items.count == 6
            ok = ok && self.icon.menu?.item(withTitle:"聆听一些njs")?.action == #selector(self.listenToNewJeans)
            ok = ok && Jukebox.script != nil && Jukebox.app != nil
            self.menuDidClose(self.icon.menu!)
            self.resumeClock()
            ok = ok && self.panel.isVisible
            self.toggleHide(); self.toggleEffects()
            self.resize(self.icon.menu!.item(at:3)!.submenu!.item(at:3)!)
            self.tick(); ok = ok && self.panel.frame.size.width==104
            ok = ok && self.panel.picture.bounds.size.width==104
            ok = ok && self.panel.picture.superlayer != nil
            if let image=self.panel.picture.contents as AnyObject? {
                let tile=image as! CGImage
                ok = ok && tile.width>=208
            }
            print("Smoke test \(ok ? "passed" : "failed") | "+details+" | pause, resume, resize, menu callbacks, layer size")
            fflush(stdout)
            if !ok {exit(3)}
            self.quit()
        }
    }
}

@main struct BlueFlight {
    static func main() {
        Login.handleCommand()
        let app=NSApplication.shared
        let controller=FlightController()
        app.delegate=controller
        withExtendedLifetime(controller){app.run()}
    }
}
