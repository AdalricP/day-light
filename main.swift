// day-light: a squircle of light that shows how late it is without a clock.
// It sits at the top right, always. The mouse opens a soft see-through circle in it.
// Every 90 minutes a burst of glints passes through it (glimmer.swift).
// Clicks go through it. Open the app to turn it on, open it again to turn it off.
//   --hour 18.5   pretend it is that hour
//   --glimmer      play the glints every 10 seconds
// It starts with the Mac; turn that off in System Settings > Login Items, or with:
//   --login off   do not start with the Mac (or on)
//   --strip       one window with several hours side by side, for tuning the colours
import AppKit
import ServiceManagement
import SwiftUI

// MARK: - The light

typealias RGB = SIMD3<Double>

func rgb(_ hex: UInt32) -> RGB {
    RGB(Double(hex >> 16 & 255), Double(hex >> 8 & 255), Double(hex & 255)) / 255
}

/// What the light looks like at one hour. Everything between two hours is blended.
struct Light {
    var hour: Double
    var top, bottom: RGB      // the air
    var glow, core: RGB       // the halo and the lamp itself
    var x, y: Double          // where the lamp hangs, 0...1 from top left
    var reach: Double         // how far the halo spreads
    var power: Double         // how lit it is

    static let day: [Light] = [
        // Night is midnight blue all the way through, from about 22 to 5:30.
        Light(hour: 0,    top: rgb(0x030718), bottom: rgb(0x0B1745), glow: rgb(0x2B4699), core: rgb(0x8FA8F0), x: 0.56, y: 0.80, reach: 0.62, power: 0.60),
        Light(hour: 3,    top: rgb(0x020512), bottom: rgb(0x091339), glow: rgb(0x243C88), core: rgb(0x7F98E0), x: 0.50, y: 0.84, reach: 0.58, power: 0.55),
        Light(hour: 5.5,  top: rgb(0x040A22), bottom: rgb(0x0F1F55), glow: rgb(0x3050A6), core: rgb(0x94ADF2), x: 0.40, y: 0.84, reach: 0.62, power: 0.60),
        Light(hour: 6.75, top: rgb(0x1B2F5E), bottom: rgb(0xC9764A), glow: rgb(0xFFA561), core: rgb(0xFFE3B8), x: 0.32, y: 0.74, reach: 0.66, power: 0.85),
        Light(hour: 8,    top: rgb(0x3E86D6), bottom: rgb(0xB9DBF2), glow: rgb(0xFFE9C4), core: rgb(0xFFFBF0), x: 0.36, y: 0.50, reach: 0.72, power: 0.90),
        Light(hour: 12,   top: rgb(0x1F7BE8), bottom: rgb(0x8CCBFA), glow: rgb(0xE2F4FF), core: rgb(0xFFFFFF), x: 0.50, y: 0.32, reach: 0.82, power: 1.00),
        Light(hour: 15.5, top: rgb(0x2C7FDD), bottom: rgb(0xB5D6EE), glow: rgb(0xFFF0CF), core: rgb(0xFFFDF3), x: 0.60, y: 0.42, reach: 0.78, power: 0.95),
        Light(hour: 17.5, top: rgb(0x4B77B8), bottom: rgb(0xFFAA5C), glow: rgb(0xFFC069), core: rgb(0xFFF1CC), x: 0.66, y: 0.56, reach: 0.78, power: 1.00),
        Light(hour: 18.75,top: rgb(0x2B2A55), bottom: rgb(0xF0641E), glow: rgb(0xFF7A26), core: rgb(0xFFD595), x: 0.67, y: 0.68, reach: 0.76, power: 1.00),
        Light(hour: 20.5, top: rgb(0x0D0C18), bottom: rgb(0x5E220C), glow: rgb(0xF2601A), core: rgb(0xFFB467), x: 0.64, y: 0.76, reach: 0.62, power: 0.88),
        Light(hour: 22,   top: rgb(0x040920), bottom: rgb(0x0E1B4E), glow: rgb(0x2F4BA0), core: rgb(0x94ADF2), x: 0.60, y: 0.80, reach: 0.62, power: 0.62),
    ]

    static func at(_ hour: Double) -> Light {
        let i = day.lastIndex { $0.hour <= hour } ?? 0
        let a = day[i]
        var b = day[(i + 1) % day.count]
        if b.hour <= a.hour { b.hour += 24 }
        let raw = (hour - a.hour) / (b.hour - a.hour)
        let t = raw * raw * (3 - 2 * raw)
        func mix(_ p: RGB, _ q: RGB) -> RGB { p + (q - p) * t }
        func mix(_ p: Double, _ q: Double) -> Double { p + (q - p) * t }
        return Light(hour: hour, top: mix(a.top, b.top), bottom: mix(a.bottom, b.bottom),
                     glow: mix(a.glow, b.glow), core: mix(a.core, b.core),
                     x: mix(a.x, b.x), y: mix(a.y, b.y),
                     reach: mix(a.reach, b.reach), power: mix(a.power, b.power))
    }
}

func color(_ c: RGB, _ opacity: Double = 1) -> Color {
    Color(.sRGB, red: c.x, green: c.y, blue: c.z, opacity: opacity)
}

/// A little noise, so the dark gradients do not show bands.
let grain: Image = {
    let n = 256
    var px = (0..<n * n).map { _ in UInt8.random(in: 0...255) }
    let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    return Image(decorative: ctx.makeImage()!, scale: 2)
}()

let side: CGFloat = 150
let squircle = RoundedRectangle(cornerRadius: 48, style: .continuous)

func rim(_ white: Double, _ far: Color) -> LinearGradient {
    LinearGradient(stops: [
        .init(color: .white.opacity(white), location: 0),
        .init(color: .white.opacity(white * 0.12), location: 0.38),
        .init(color: .white.opacity(white * 0.08), location: 0.62),
        .init(color: far, location: 1),
    ], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Just the colours, without the glass.
struct Air: View {
    let l: Light
    var body: some View {
        let at = UnitPoint(x: l.x, y: l.y)
        ZStack {
            LinearGradient(colors: [color(l.top), color(l.bottom)], startPoint: .top, endPoint: .bottom)
            RadialGradient(stops: [
                .init(color: color(l.glow, 0.34 * l.power), location: 0),
                .init(color: color(l.glow, 0.24 * l.power), location: 0.3),
                .init(color: color(l.glow, 0.09 * l.power), location: 0.65),
                .init(color: color(l.glow, 0), location: 1),
            ], center: at, startRadius: 0, endRadius: side * l.reach)
            RadialGradient(stops: [
                .init(color: color(l.core, 0.16 * l.power), location: 0),
                .init(color: color(l.core, 0.125 * l.power), location: 0.22),
                .init(color: color(l.core, 0.06 * l.power), location: 0.48),
                .init(color: color(l.core, 0.018 * l.power), location: 0.75),
                .init(color: color(l.core, 0), location: 1),
            ], center: at, startRadius: 0, endRadius: side * 0.52)
            grain.resizable(resizingMode: .tile).blendMode(.overlay).opacity(0.04)
        }
        .frame(width: side, height: side)
    }
}

struct Lamp: View {
    let hour: () -> Double

    var body: some View {
        // A still picture, redrawn now and then: it is always on screen, so it should cost nothing.
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            let l = Light.at(hour())
            let light = Air(l: l)
            light.clipShape(squircle)
            // The glass lies over the light, so its edge bends the colours.
            .overlay { Color.clear.glassEffect(.clear, in: squircle).environment(\.colorScheme, .dark) }
            // Glass greys what is under it, so the middle gets the bare light back. Night must be dark.
            .overlay { light.mask { squircle.inset(by: 7).blur(radius: 6) }.opacity(0.9) }
            // One thin bright line, lit from the top left.
            .overlay {
                squircle.strokeBorder(rim(0.5, color(l.core, 0.35 * l.power)), lineWidth: 1)
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
        }
        .frame(width: side, height: side)
    }
}

// MARK: - Sitting in the corner

let calendar = Calendar.current
func clockHour() -> Double {
    let c = calendar.dateComponents([.hour, .minute, .second], from: .now)
    return Double(c.hour!) + Double(c.minute!) / 60 + Double(c.second!) / 3600
}

@Observable final class Stage {
    var lit = false
    var glint: CGImage?   // the light as it was when a glint set off
    var mouse: CGPoint?   // in the panel, from its top left; nil when too far away to matter
}

/// How far from the mouse the light is back to full.
let holeReach: CGFloat = 170

/// Everything except a large soft circle around the mouse.
struct Hole: View {
    let mouse: CGPoint?
    var body: some View {
        if let mouse {
            GeometryReader { g in
                RadialGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .clear, location: 0.28),
                    .init(color: .black.opacity(0.16), location: 0.45),
                    .init(color: .black.opacity(0.5), location: 0.64),
                    .init(color: .black.opacity(0.84), location: 0.83),
                    .init(color: .black, location: 1),
                ], center: UnitPoint(x: mouse.x / g.size.width, y: mouse.y / g.size.height),
                   startRadius: 0, endRadius: holeReach)
            }
        } else {
            Color.black
        }
    }
}

struct Corner: View {
    let stage: Stage
    let hour: () -> Double

    var body: some View {
        Lamp(hour: hour)
            .overlay {
                if let glint = stage.glint {
                    GlimmerSweep(light: glint) { stage.glint = nil }.clipShape(squircle)
                }
            }
            .opacity(stage.lit ? 1 : 0)
            .frame(width: side + 60, height: side + 60)
            .mask { Hole(mouse: stage.mouse) }
    }
}

@MainActor final class App: NSObject, NSApplicationDelegate {
    let stage = Stage()
    var panel: NSPanel!
    var timer: Timer?
    var mouseWatch: Any?
    var nextGlint = Date.now + 3
    var hour: () -> Double { { [fakeHour] in fakeHour ?? clockHour() } }
    let fakeHour: Double?

    init(fakeHour: Double?) { self.fakeHour = fakeHour }

    /// Starts with the Mac. Asked for only once, so turning it off in System Settings sticks.
    func startWithMac() {
        let asked = "askedToStartWithMac"
        // macOS runs a fresh download from a temporary copy, which would be gone next time.
        guard fakeHour == nil, !UserDefaults.standard.bool(forKey: asked),
              !Bundle.main.bundlePath.contains("/AppTranslocation/") else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: asked)
        } catch { NSLog("day-light: cannot start with the Mac: \(error)") }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        startWithMac()
        panel = NSPanel(contentRect: .init(x: 0, y: 0, width: side + 60, height: side + 60),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: Corner(stage: stage, hour: hour))

        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.5
        mouseWatch = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            MainActor.assumeIsolated { self?.follow() }
        }
        place()
        panel.orderFrontRegardless()
        withAnimation(.smooth(duration: 1.2)) { stage.lit = true }
    }

    /// Opening the app again while it runs turns it off.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        withAnimation(.smooth(duration: 0.8)) { stage.lit = false } completion: { NSApp.terminate(nil) }
        return false
    }

    func tick() {
        place()
        follow()
        if .now >= nextGlint {
            nextGlint = .now + (CommandLine.arguments.contains("--glimmer") ? 10 : 90 * 60)
            let picture = ImageRenderer(content: Air(l: Light.at(hour())))
            picture.scale = 2
            stage.glint = picture.cgImage
        }
    }

    /// The mouse opens a hole in it, so it is never in the way.
    func follow() {
        let m = NSEvent.mouseLocation, f = panel.frame
        let close = f.insetBy(dx: -holeReach, dy: -holeReach).contains(m)
        let hole = close ? CGPoint(x: m.x - f.minX, y: f.maxY - m.y) : nil
        if stage.mouse != hole { stage.mouse = hole }
    }

    /// The top right of the main screen, under the menu bar. Checked again in case the screen changes.
    func place() {
        guard let screen = NSScreen.screens.first else { return }
        // 30 of the panel is empty margin, so this leaves gaps of 16.
        let origin = NSPoint(x: screen.frame.maxX - panel.frame.width + 14,
                             y: screen.visibleFrame.maxY - panel.frame.height + 14)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }

}

// MARK: - Start

let args = CommandLine.arguments
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
var fakeHour: Double?
if let i = args.firstIndex(of: "--hour"), i + 1 < args.count { fakeHour = Double(args[i + 1]) }

if let i = args.firstIndex(of: "--login"), i + 1 < args.count {
    do { try args[i + 1] == "on" ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
    catch { print("could not change it: \(error.localizedDescription)"); exit(1) }
    UserDefaults.standard.set(true, forKey: "askedToStartWithMac")
    print("start with the Mac: \(args[i + 1])")
    exit(0)
}

if args.contains("--strip") {
    let hours: [Double] = [6.25, 8, 12, 17.5, 18.75, 20.5, 22.5, 0.5, 3]
    let row = HStack(spacing: 22) { ForEach(hours, id: \.self) { h in Lamp(hour: { h }) } }
        .padding(44)
        .background(LinearGradient(colors: [Color(white: 0.86), Color(white: 0.62)], startPoint: .topLeading, endPoint: .bottomTrailing))
    let host = NSHostingView(rootView: row)
    let w = NSWindow(contentRect: .init(origin: .init(x: 60, y: 300), size: host.fittingSize),
                     styleMask: [.borderless], backing: .buffered, defer: false)
    w.contentView = host
    w.level = .floating
    w.orderFrontRegardless()
    print(w.windowNumber)
    fflush(stdout)
    app.run()
} else {
    let delegate = MainActor.assumeIsolated { App(fakeHour: fakeHour) }
    app.delegate = delegate
    app.run()
}
