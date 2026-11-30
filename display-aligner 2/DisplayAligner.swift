// DisplayAligner.swift  —  v1.1
// Aligns your external monitor's position in macOS's display arrangement with
// where it physically sits, so the cursor crosses between screens without a jump.
//
// Build the app:   bash build.sh
// Or run directly:  swift DisplayAligner.swift
//
// Step 1 – Calibrate: click two points on the external screen that are physically
//          lined up with the two ends of the MacBook screen's edge (left then right,
//          or top then bottom). Swapped or implausible clicks are caught.
// Step 2 – Fine-tune: move the cursor back and forth across the gap. A line follows
//          the cursor on BOTH screens; slide the external with the arrow keys until
//          the two lines form one straight line. Return saves, Esc restores.

import AppKit
import CoreGraphics

// MARK: - Displays

struct Disp {
    let id: CGDirectDisplayID
    var bounds: CGRect { CGDisplayBounds(id) }          // global, top-left origin, points
    var isMain: Bool { CGDisplayIsMain(id) != 0 }
    var mmSize: CGSize { CGDisplayScreenSize(id) }
    var screen: NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }
    var name: String { screen?.localizedName ?? "Display \(id)" }
}

func activeDisplays() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    CGGetActiveDisplayList(0, nil, &count)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    CGGetActiveDisplayList(count, &ids, &count)
    return Array(ids.prefix(Int(count)))
}

enum Side: String {
    case above, below, left, right
    /// above/below → the shared edge is horizontal and alignment happens along x
    var vertical: Bool { self == .above || self == .below }
}

func detectSide(mb m: CGRect, ext e: CGRect) -> Side {
    if e.maxY <= m.minY + 1 { return .above }
    if e.minY >= m.maxY - 1 { return .below }
    if e.maxX <= m.minX + 1 { return .left }
    if e.minX >= m.maxX - 1 { return .right }
    let dx = (e.midX - m.midX) / (m.width + e.width)
    let dy = (e.midY - m.midY) / (m.height + e.height)
    return abs(dx) > abs(dy) ? (dx < 0 ? .left : .right) : (dy < 0 ? .above : .below)
}

// MARK: - Alerts & screen checks

/// Shows a dialog and returns the index of the button clicked.
@discardableResult
func ask(_ title: String, _ info: String, _ buttons: [String], style: NSAlert.Style = .warning) -> Int {
    let a = NSAlert()
    a.messageText = title
    a.informativeText = info
    a.alertStyle = style
    for b in buttons { a.addButton(withTitle: b) }
    NSApp.activate(ignoringOtherApps: true)
    return a.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
}

enum ScreenCheck {
    case ok(CGDirectDisplayID, CGDirectDisplayID)
    case problem(String, String)
    case choose(CGDirectDisplayID, [CGDirectDisplayID])
}

func checkScreens() -> ScreenCheck {
    let ids = activeDisplays()
    guard let mb = ids.first(where: { CGDisplayIsBuiltin($0) != 0 }) else {
        return .problem("Can't see the MacBook's screen",
                        "Display Aligner lines up an external screen with the MacBook's own screen, so the lid has to be open.\n\nOpen the lid, then click Try Again.")
    }
    if CGDisplayIsInMirrorSet(mb) != 0 {
        return .problem("Your screens are mirrored",
                        "Both screens are showing the same picture, so there's nothing to line up.\n\nIn System Settings › Displays, set the external screen to “Extended display”, then click Try Again.")
    }
    let exts = ids.filter { $0 != mb && CGDisplayMirrorsDisplay($0) == 0 }
    if exts.isEmpty {
        return .problem("Only one screen found",
                        "Only the MacBook's own screen is connected right now.\n\nPlug in your external screen, wait until your desktop appears on it, then click Try Again.")
    }
    return exts.count == 1 ? .ok(mb, exts[0]) : .choose(mb, exts)
}

/// Loops until there is exactly one MacBook screen + one chosen external, or the user quits.
func pickScreens() -> (mb: CGDirectDisplayID, ext: CGDirectDisplayID)? {
    while true {
        switch checkScreens() {
        case .ok(let mb, let ext):
            return (mb, ext)
        case .problem(let title, let info):
            if ask(title, info, ["Try Again", "Quit"]) != 0 { return nil }
        case .choose(let mb, let exts):
            let shown = Array(exts.prefix(3))
            let raw = shown.map { Disp(id: $0).name }
            let names = raw.enumerated().map { i, n in raw.filter { $0 == n }.count > 1 ? "\(n) (#\(i + 1))" : n }
            let r = ask("\(exts.count) external screens found",
                        "Which one do you want to line up with your MacBook?\nTo line up another one afterwards, just open Display Aligner again.",
                        names + ["Quit"], style: .informational)
            if r >= 0 && r < shown.count { return (mb, shown[r]) }
            return nil
        }
    }
}

// MARK: - Windows

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class OverlayView: NSView {
    weak var controller: Controller?
    let dispID: CGDirectDisplayID
    init(frame: NSRect, dispID: CGDirectDisplayID) {
        self.dispID = dispID
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func keyDown(with event: NSEvent) { controller?.key(event) }
    override func mouseDown(with event: NSEvent) { controller?.click(on: dispID) }
    override func draw(_ dirtyRect: NSRect) { controller?.draw(in: self) }
}

// MARK: - Drawing helpers

func fill(_ r: NSRect, _ c: NSColor) { c.setFill(); r.fill(using: .sourceOver) }

func dot(_ p: NSPoint, r: CGFloat, _ c: NSColor) {
    c.setFill()
    NSBezierPath(ovalIn: NSRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)).fill()
}

func line(_ a: NSPoint, _ b: NSPoint, _ c: NSColor, width: CGFloat = 2, dashed: Bool = false) {
    let p = NSBezierPath()
    p.move(to: a); p.line(to: b); p.lineWidth = width
    if dashed { let d: [CGFloat] = [10, 6]; p.setLineDash(d, count: 2, phase: 0) }
    c.setStroke(); p.stroke()
}

func text(_ s: String, in r: NSRect, size: CGFloat, bold: Bool = false, color: NSColor = .white,
          align: NSTextAlignment = .center) {
    let ps = NSMutableParagraphStyle(); ps.alignment = align; ps.lineSpacing = 4
    let attrs: [NSAttributedString.Key: Any] = [
        .font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size),
        .foregroundColor: color, .paragraphStyle: ps,
    ]
    (s as NSString).draw(in: r, withAttributes: attrs)
}

// MARK: - Controller

enum Phase { case calibrate, confirm, tune }

final class Controller: NSObject {
    let mb: Disp, ext: Disp
    var side: Side
    var phase: Phase = .calibrate
    var points: [CGFloat] = []          // clicked along-edge coordinates (global)
    var rel: CGPoint                    // external origin relative to MacBook origin
    let originalRel: CGPoint
    var changed = false
    var quitting = false
    var message = ""
    var warning = ""
    var advice = ""
    var cursor = CGPoint.zero
    let startCount: Int
    var noticedExtra = false
    var windows: [CGDirectDisplayID: (OverlayWindow, OverlayView)] = [:]
    var timer: Timer?

    init(mb: Disp, ext: Disp) {
        self.mb = mb; self.ext = ext
        side = detectSide(mb: mb.bounds, ext: ext.bounds)
        let r = Controller.measureRel(mb: mb, ext: ext)
        rel = r; originalRel = r
        startCount = activeDisplays().count
    }

    static func measureRel(mb: Disp, ext: Disp) -> CGPoint {
        let e = ext.bounds, m = mb.bounds
        return CGPoint(x: e.minX - m.minX, y: e.minY - m.minY)
    }

    // Lengths along the shared edge
    var mbLen: CGFloat { side.vertical ? mb.bounds.width : mb.bounds.height }
    var extLen: CGFloat { side.vertical ? ext.bounds.width : ext.bounds.height }
    var firstName: String { side.vertical ? "LEFT" : "TOP" }
    var secondName: String { side.vertical ? "RIGHT" : "BOTTOM" }

    /// External placed flush against the chosen side, at `along` offset.
    func snug(_ along: CGFloat) -> CGPoint {
        let m = mb.bounds.size, e = ext.bounds.size
        let a = min(max(along, -extLen + 40), mbLen - 40)  // keep the screens touching
        switch side {
        case .above: return CGPoint(x: a, y: -e.height)
        case .below: return CGPoint(x: a, y: m.height)
        case .left:  return CGPoint(x: -e.width, y: a)
        case .right: return CGPoint(x: m.width, y: a)
        }
    }

    func apply(permanent: Bool) {
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let c = cfg else {
            message = "macOS refused to start a display configuration."; return
        }
        if ext.isMain {
            // The main display (menu bar) is pinned at (0,0), so move the MacBook instead.
            CGConfigureDisplayOrigin(c, mb.id, Int32((-rel.x).rounded()), Int32((-rel.y).rounded()))
        } else {
            let o = mb.bounds.origin
            CGConfigureDisplayOrigin(c, ext.id, Int32((o.x + rel.x).rounded()), Int32((o.y + rel.y).rounded()))
        }
        let err = CGCompleteDisplayConfiguration(c, permanent ? .permanently : .forSession)
        if err != .success { message = "Couldn't apply arrangement (error \(err.rawValue))." }
        changed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.reposition() }
    }

    // MARK: Lifecycle

    func start() {
        for d in [mb, ext] { makeWindow(for: d) }
        windows[ext.id]?.0.makeKeyAndOrderFront(nil)
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.screensChanged() }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
    }

    func makeWindow(for d: Disp) {
        guard let s = d.screen else { return }
        let w = OverlayWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.setFrame(s.frame, display: false)
        w.level = .screenSaver
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let v = OverlayView(frame: NSRect(origin: .zero, size: s.frame.size), dispID: d.id)
        v.controller = self
        w.contentView = v
        w.makeFirstResponder(v)
        w.orderFrontRegardless()
        windows[d.id] = (w, v)
    }

    /// Called whenever macOS reports a display change (including our own moves).
    func screensChanged() {
        guard !quitting else { return }
        let ids = activeDisplays()
        if !ids.contains(ext.id) || !ids.contains(mb.id) || CGDisplayIsInMirrorSet(ext.id) != 0 {
            screenLost(); return
        }
        if ids.count > startCount && !noticedExtra {
            noticedExtra = true
            message = "Another screen was just connected. I'm ignoring it and only lining up “\(ext.name)”."
        }
        reposition()
    }

    func screenLost() {
        quitting = true
        timer?.invalidate()
        windows.values.forEach { $0.0.orderOut(nil) }
        ask("A screen was disconnected",
            "One of the screens went away (unplugged, lid closed or mirroring turned on) while lining them up, so I stopped. Nothing was saved.\n\nReconnect it and open Display Aligner again.",
            ["OK"])
        NSApp.terminate(nil)
    }

    func reposition() {
        for (id, (w, _)) in windows {
            if let s = Disp(id: id).screen { w.setFrame(s.frame, display: true) }
        }
        redraw()
    }

    func tick() {
        let c = CGEvent(source: nil)?.location ?? .zero
        if c != cursor { cursor = c; redraw() }
    }

    func redraw() { windows.values.forEach { $0.1.needsDisplay = true } }

    // MARK: Input

    func click(on id: CGDirectDisplayID) {
        guard phase == .calibrate, !quitting else { return }
        guard id == ext.id else { message = "Click on the EXTERNAL screen, not the MacBook."; redraw(); return }
        let v = side.vertical ? cursor.x : cursor.y
        if let first = points.first {
            // The 2nd click must be to the right of (or below) the 1st one.
            if v <= first {
                points = []
                message = side.vertical
                    ? "Swapped? Your 2nd click was to the LEFT of your 1st. Click above the MacBook's LEFT edge first, then its RIGHT edge. Starting over."
                    : "Swapped? Your 2nd click was ABOVE your 1st. Click level with the MacBook's TOP edge first, then its BOTTOM edge. Starting over."
                NSSound.beep()
            } else {
                points.append(v)
                validate()
            }
        } else {
            points.append(v)
            message = ""
        }
        redraw()
    }

    func key(_ e: NSEvent) {
        guard !quitting else { return }
        let flags = e.modifierFlags
        if flags.contains(.command), e.charactersIgnoringModifiers == "q" { cancel(); return }
        switch e.keyCode {
        case 53: cancel()                                                    // Esc
        case 36, 76:                                                         // Return / Enter
            if phase == .tune { save() } else if phase == .confirm { commit() }
        case 123, 124, 125, 126:                                             // arrows
            if phase == .calibrate {
                side = [123: .left, 124: .right, 125: .below, 126: .above][e.keyCode]!
                points = []; message = ""
            } else if phase == .tune {
                nudge(e.keyCode, step: flags.contains(.shift) ? 1 : 5)
            }
        case 15:                                                             // R
            if phase != .calibrate { restartCalibration() }
        case 17: if phase == .calibrate { tuneFromCurrent() }                // T
        case 51:                                                             // Delete
            if phase == .confirm { restartCalibration() }
            else if phase == .calibrate, !points.isEmpty { points.removeLast(); message = "" }
        default: break
        }
        redraw()
    }

    func restartCalibration() { phase = .calibrate; points = []; message = ""; warning = "" }

    func nudge(_ k: UInt16, step: CGFloat) {
        // Arrows move the guide line on the EXTERNAL screen in the arrow's direction.
        var along = side.vertical ? rel.x : rel.y
        if side.vertical {
            if k == 124 { along -= step } else if k == 123 { along += step } else { return }
        } else {
            if k == 126 { along += step } else if k == 125 { along -= step } else { return }
        }
        rel = snug(along)
        apply(permanent: false)
    }

    func tuneFromCurrent() {
        let cur = Controller.measureRel(mb: mb, ext: ext)
        rel = snug(side.vertical ? cur.x : cur.y)
        apply(permanent: false)
        phase = .tune
        message = ""
    }

    // MARK: Calibration math

    /// Positions of the two clicks on the external, in its own points, and the distance between them.
    func clickSpan() -> (q1: CGFloat, q2: CGFloat, span: CGFloat) {
        let e = ext.bounds
        let extA = side.vertical ? e.minX : e.minY
        let q1 = points[0] - extA, q2 = points[1] - extA
        return (q1, q2, q2 - q1)
    }

    func validate() {
        let span = clickSpan().span
        guard span > 20 else {
            points = []; message = "Those two clicks are too close together. Starting over."; NSSound.beep(); return
        }
        if let w = sizeWarning(span: span) {
            warning = w
            phase = .confirm
            NSSound.beep()
            return
        }
        commit()
    }

    /// Compares how far apart the clicks are in real life with the MacBook screen's real size.
    func sizeWarning(span: CGFloat) -> String? {
        let extMm = side.vertical ? ext.mmSize.width : ext.mmSize.height
        let mbMm = side.vertical ? mb.mmSize.width : mb.mmSize.height
        guard extMm > 0, mbMm > 0 else { return nil }
        let clickedMm = span * extMm / extLen
        let r = clickedMm / mbMm
        guard r < 0.75 || r > 1.33 else { return nil }
        return String(format: "Your two clicks are about %.0f cm apart, but your MacBook screen is about %.0f cm %@. One of them is probably in the wrong spot.",
                      clickedMm / 10, mbMm / 10, side.vertical ? "wide" : "tall")
    }

    func commit() {
        let (q1, q2, span) = clickSpan()
        // Put the MacBook's centre exactly under/next to the matching point on the external.
        rel = snug(mbLen / 2 - (q1 + q2) / 2)
        apply(permanent: false)
        phase = .tune
        warning = ""; message = ""
        advice = scaleAdvice(span: span)
    }

    /// macOS moves the cursor 1 point = 1 point between screens. If the two screens have
    /// different physical point sizes, alignment can only be perfect at one spot.
    func scaleAdvice(span: CGFloat) -> String {
        let mbMm = side.vertical ? mb.mmSize.width : mb.mmSize.height
        let ratio = span / mbLen
        guard abs(1 - ratio) > 0.04 else { return "Both screens have nearly the same point size, so it lines up along the whole edge." }
        let driftMm = mbMm > 0 ? (mbMm / 2) * abs(1 - mbLen / span) : 0
        var s = String(format: "The two screens use different point sizes (×%.2f), so the cursor lines up exactly at the centre and drifts about %.0f mm by the ends.", ratio, driftMm)
        if let mode = suggestMode(idealAlong: Double(extLen * mbLen / span)) {
            s += "\nFor a closer match along the whole edge, set the external to “\(mode)” in System Settings › Displays, then run this again."
        }
        return s
    }

    func suggestMode(idealAlong ideal: Double) -> String? {
        let opts = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(ext.id, opts) as? [CGDisplayMode],
              let cur = CGDisplayCopyDisplayMode(ext.id) else { return nil }
        let aspect = Double(cur.width) / Double(cur.height)
        let vertical = side.vertical
        func along(_ m: CGDisplayMode) -> Double { vertical ? Double(m.width) : Double(m.height) }
        let candidates = modes.filter {
            $0.isUsableForDesktopGUI() && abs(Double($0.width) / Double($0.height) - aspect) < 0.02
        }
        guard let best = candidates.min(by: { abs(along($0) - ideal) < abs(along($1) - ideal) }),
              abs(along(best) - ideal) < abs(along(cur) - ideal) else { return nil }
        return "looks like \(best.width) × \(best.height)"
    }

    // MARK: Finish

    func save() {
        apply(permanent: true)
        quitting = true
        message = "Saved ✓  Your screens are lined up."
        redraw()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { NSApp.terminate(nil) }
    }

    func cancel() {
        if changed { rel = originalRel; apply(permanent: true) }
        quitting = true
        message = changed ? "Cancelled. Your old layout is back." : "Bye!"
        redraw()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSApp.terminate(nil) }
    }

    // MARK: Drawing

    func draw(in view: OverlayView) {
        let id = view.dispID
        let b = CGDisplayBounds(id)
        let w = view.bounds.width, h = view.bounds.height
        fill(view.bounds, NSColor.black.withAlphaComponent(0.55))

        // Global CG -> local view coords
        func lx(_ gx: CGFloat) -> CGFloat { gx - b.minX }
        func ly(_ gy: CGFloat) -> CGFloat { h - (gy - b.minY) }
        func guide(_ along: CGFloat, _ c: NSColor, width: CGFloat = 2, dashed: Bool = false) {
            if side.vertical { let x = lx(along); line(NSPoint(x: x, y: 0), NSPoint(x: x, y: h), c, width: width, dashed: dashed) }
            else { let y = ly(along); line(NSPoint(x: 0, y: y), NSPoint(x: w, y: y), c, width: width, dashed: dashed) }
        }
        /// Small label next to a clicked line, placed by the edge that faces the MacBook.
        func label(_ s: String, at along: CGFloat) {
            let r: NSRect
            switch side {
            case .above: r = NSRect(x: lx(along) - 80, y: 24, width: 160, height: 26)
            case .below: r = NSRect(x: lx(along) - 80, y: h - 50, width: 160, height: 26)
            case .left:  r = NSRect(x: w - 190, y: ly(along) + 4, width: 170, height: 26)
            case .right: r = NSRect(x: 20, y: ly(along) + 4, width: 170, height: 26)
            }
            fill(r, NSColor.black.withAlphaComponent(0.6))
            text(s, in: r.insetBy(dx: 0, dy: 3), size: 15, bold: true, color: .systemGreen)
        }
        let body = NSRect(x: 60, y: h * 0.22, width: w - 120, height: h * 0.5)
        let cursorAlong = side.vertical ? cursor.x : cursor.y

        switch phase {
        case .calibrate, .confirm:
            if id == mb.id {
                // Mark the two ends of the shared edge on the MacBook.
                let i: CGFloat = 18
                let corners: [NSPoint]
                switch side {
                case .above: corners = [NSPoint(x: i, y: h - i), NSPoint(x: w - i, y: h - i)]
                case .below: corners = [NSPoint(x: i, y: i), NSPoint(x: w - i, y: i)]
                case .left:  corners = [NSPoint(x: i, y: h - i), NSPoint(x: i, y: i)]
                case .right: corners = [NSPoint(x: w - i, y: h - i), NSPoint(x: w - i, y: i)]
                }
                for (n, p) in corners.enumerated() {
                    let c: NSColor = n < points.count ? .systemGreen : (n == points.count ? .systemYellow : .gray)
                    dot(p, r: 14, c)
                }
                text("""
                     Screens: MacBook + \(ext.name)
                     Look at the external screen.
                     External is \(side.rawValue.uppercased()) the MacBook. Wrong? Press ↑ ↓ ← → to say where it really is.
                     T = skip to fine-tuning   ·   Delete = undo click   ·   Esc = quit
                     """, in: body, size: 20)
                if !message.isEmpty { text(message, in: body.offsetBy(dx: 0, dy: -130), size: 22, bold: true, color: .systemOrange) }
            } else {
                for (n, p) in points.enumerated() {
                    guide(p, .systemGreen, width: 3)
                    label("\(n == 0 ? firstName : secondName) edge ✓", at: p)
                }
                if phase == .confirm {
                    text("Hmm, double-check your clicks", in: body.offsetBy(dx: 0, dy: 60), size: 30, bold: true, color: .systemOrange)
                    text(warning, in: body, size: 22)
                    text("Return = use them anyway   ·   Delete = click again   ·   Esc = quit",
                         in: body.offsetBy(dx: 0, dy: -120), size: 20, color: .systemYellow)
                } else {
                    if b.contains(cursor) {
                        // After the 1st click, the aiming line turns red on the wrong side of it.
                        let wrong = points.count == 1 && cursorAlong <= points[0]
                        guide(cursorAlong, wrong ? .systemRed : .systemCyan, width: wrong ? 2 : 1, dashed: !wrong)
                    }
                    text("Step \(min(points.count + 1, 2)) of 2", in: body.offsetBy(dx: 0, dy: 60), size: 22, color: .systemYellow)
                    text(instruction(), in: body, size: 34, bold: true)
                    let hint = points.count == 1
                        ? "The aiming line turns red if you're on the wrong side of your first click."
                        : "Line it up with the lit part of the MacBook screen (the yellow dot). A ruler or a sheet of paper held against the MacBook makes this easy to sight."
                    text(hint, in: body.offsetBy(dx: 0, dy: -150), size: 18, color: .lightGray)
                    if !message.isEmpty { text(message, in: body.offsetBy(dx: 0, dy: -220), size: 22, bold: true, color: .systemOrange) }
                }
            }

        case .tune:
            guide(cursorAlong, .systemPink, width: 3)
            let keys = side.vertical ? "← →" : "↑ ↓"
            let offset = Int(side.vertical ? rel.x : rel.y)
            text("""
                 Move the cursor back and forth between the screens. A line follows it on both.
                 Press \(keys) to slide the line on the external screen until the two lines make one straight line across the gap.
                 Shift + arrow = 1 pt steps  ·  Return = save  ·  R = recalibrate  ·  Esc = cancel & restore
                 Offset: \(offset) pt
                 """, in: body, size: 20)
            if !advice.isEmpty { text(advice, in: body.offsetBy(dx: 0, dy: -170), size: 16, color: .lightGray) }
            if !message.isEmpty {
                let ok = message.hasPrefix("Saved")
                text(message, in: body.offsetBy(dx: 0, dy: -240), size: ok ? 30 : 20, bold: true, color: ok ? .systemGreen : .systemOrange)
            }
        }
    }

    func instruction() -> String {
        let first = points.isEmpty
        switch side {
        case .above, .below:
            let rel = side == .above ? "ABOVE" : "BELOW"
            return "Click the spot on this screen that is directly \(rel) the \(first ? "LEFT" : "RIGHT") edge of the MacBook screen"
        case .left, .right:
            let edge = side == .left ? "right" : "left"
            return "Near this screen's \(edge) edge, click the spot exactly LEVEL with the \(first ? "TOP" : "BOTTOM") edge of the MacBook screen"
        }
    }
}

// MARK: - Main

let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.activate(ignoringOtherApps: true)

guard let pair = pickScreens() else { exit(0) }
let controller = Controller(mb: Disp(id: pair.mb), ext: Disp(id: pair.ext))
controller.start()
app.run()
