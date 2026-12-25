// Mira: toggles between two display arrangements from the menu bar or by hotkey:
// ⌃⌥⌘D flips, ⌃⌥⌘1 is side by side, ⌃⌥⌘2 is stacked.
import AppKit
import Carbon.HIToolbox
import ColorSync
import ServiceManagement

// MARK: - Displays

/// Display UUID -> [x, y] origin. The display at (0, 0) is the main one.
typealias Origins = [String: [Int]]

enum Layout: String, CaseIterable {
    case side, stacked
    var title: String { self == .side ? "Side by Side" : "Stacked" }
    var symbol: String { self == .side ? "rectangle.split.2x1" : "rectangle.split.1x2" }
    var key: String { self == .side ? "1" : "2" }
    var other: Layout { self == .side ? .stacked : .side }
}

enum Displays {
    static func active() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    // UUIDs survive replugging; numeric display IDs may not.
    static func uuid(_ id: CGDirectDisplayID) -> String? {
        guard let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, u) as String
    }

    static func current() -> Origins {
        var result = Origins()
        for id in active() {
            guard let key = uuid(id) else { continue }
            let b = CGDisplayBounds(id)
            result[key] = [Int(b.minX), Int(b.minY)]
        }
        return result
    }

    /// The laptop screen and the monitor, if exactly those two are connected.
    static func pair() -> (laptop: CGDirectDisplayID, monitor: CGDirectDisplayID)? {
        let ids = active()
        guard ids.count == 2,
              let laptop = ids.first(where: { CGDisplayIsBuiltin($0) != 0 }),
              let monitor = ids.first(where: { CGDisplayIsBuiltin($0) == 0 }) else { return nil }
        return (laptop, monitor)
    }

    /// Used until the user saves their own version. Keeps the current main display.
    static func fallback(_ layout: Layout) -> Origins? {
        guard let (laptop, monitor) = pair(),
              let l = uuid(laptop), let m = uuid(monitor) else { return nil }
        let lb = CGDisplayBounds(laptop), mb = CGDisplayBounds(monitor)
        // Laptop position relative to the monitor's top-left corner (y grows downward).
        let dx = layout == .side ? -Int(lb.width) : Int((mb.width - lb.width) / 2)
        let dy = layout == .side ? Int(mb.height - lb.height) : Int(mb.height)
        return CGDisplayIsMain(laptop) != 0
            ? [l: [0, 0], m: [-dx, -dy]]
            : [m: [0, 0], l: [dx, dy]]
    }

    static func saved(_ layout: Layout) -> Origins? {
        UserDefaults.standard.dictionary(forKey: layout.rawValue) as? Origins
    }

    /// Origins for a layout, or nil if it doesn't fit the displays connected now.
    static func origins(_ layout: Layout) -> Origins? {
        guard active().count > 1 else { return nil }
        if let s = saved(layout), Set(s.keys) == Set(current().keys) { return s }
        return fallback(layout)
    }

    static func matching() -> Layout? {
        let now = current()
        return Layout.allCases.first { layout in
            guard let want = origins(layout) else { return false }
            return want.allSatisfy { key, p in
                guard let q = now[key] else { return false }
                return abs(p[0] - q[0]) <= 2 && abs(p[1] - q[1]) <= 2
            }
        }
    }

    static func next() -> Layout {
        if let m = matching() { return m.other }
        // Arranged by hand: go to whichever layout it resembles least.
        guard let (laptop, monitor) = pair() else { return .side }
        return CGDisplayBounds(monitor).maxY <= CGDisplayBounds(laptop).minY ? .side : .stacked
    }

    static func apply(_ layout: Layout) -> Bool {
        guard let want = origins(layout) else { return false }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        for id in active() {
            guard let key = uuid(id), let p = want[key],
                  CGConfigureDisplayOrigin(config, id, Int32(p[0]), Int32(p[1])) == .success else {
                CGCancelDisplayConfiguration(config)
                return false
            }
        }
        return CGCompleteDisplayConfiguration(config, .permanently) == .success
    }
}

// MARK: - Overlay

/// A brief message on every screen, like the system volume overlay.
final class Overlay {
    private var panels: [NSPanel] = []
    private var pending: DispatchWorkItem?

    func show(_ text: String, symbol: String, after delay: TimeInterval) {
        pending?.cancel()
        clear()
        let work = DispatchWorkItem { [weak self] in self?.present(text, symbol) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func clear() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
    }

    private func present(_ text: String, _ symbol: String) {
        panels = NSScreen.screens.map { panel(text, symbol, on: $0) }
        panels.forEach { $0.orderFrontRegardless() }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let fading = self.panels
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.3
                fading.forEach { $0.animator().alphaValue = 0 }
            }, completionHandler: { fading.forEach { $0.orderOut(nil) } })
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    private func panel(_ text: String, _ symbol: String, on screen: NSScreen) -> NSPanel {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 22, weight: .medium))
        icon.contentTintColor = .labelColor
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 17, weight: .semibold)
        let stack = NSStackView(views: [icon, label])
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 22, bottom: 16, right: 24)
        let size = stack.fittingSize

        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true
        stack.frame = background.bounds
        background.addSubview(stack)

        let area = screen.visibleFrame
        let frame = NSRect(x: area.midX - size.width / 2, y: area.minY + area.height * 0.15,
                           width: size.width, height: size.height)
        let p = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.contentView = background
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        return p
    }
}

// MARK: - App

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static var shared: App!
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let overlay = Overlay()
    var hotKeys: [EventHotKeyRef?] = []

    func applicationDidFinishLaunching(_ note: Notification) {
        App.shared = self
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        NotificationCenter.default.addObserver(
            self, selector: #selector(refresh),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        registerHotKeys()
        refresh()

        // Turn on "Open at Login" once; after that the menu item decides.
        if !UserDefaults.standard.bool(forKey: "didSetLogin") {
            do {
                try SMAppService.mainApp.register()
                UserDefaults.standard.set(true, forKey: "didSetLogin")
            } catch { NSLog("Mira: login item failed: \(error)") }
        }
    }

    func registerHotKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            switch id.id {
            case 1: App.shared.flip()
            case 2: App.shared.apply(.side)
            case 3: App.shared.apply(.stacked)
            default: break
            }
            return noErr
        }, 1, &spec, nil, nil)
        for (i, key) in [kVK_ANSI_D, kVK_ANSI_1, kVK_ANSI_2].enumerated() {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                UInt32(key), UInt32(controlKey | optionKey | cmdKey),
                EventHotKeyID(signature: 0x4D49_5241, id: UInt32(i + 1)),
                GetApplicationEventTarget(), 0, &ref)
            if status != noErr { NSLog("Mira: hotkey \(i + 1) failed: \(status)") }
            hotKeys.append(ref)
        }
    }

    @objc func refresh() {
        let layout = Displays.matching()
        let image = NSImage(systemSymbolName: layout?.symbol ?? "display",
                            accessibilityDescription: "Mira: \(layout?.title ?? "no layout")")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.appearsDisabled = Displays.active().count < 2
    }

    func apply(_ layout: Layout) {
        if Displays.apply(layout) {
            // Wait for the screens to settle so the overlay lands in the right place.
            announce(layout.title, symbol: layout.symbol, after: 0.5)
        } else {
            let alone = Displays.active().count < 2
            announce(alone ? "No Monitor Connected" : "Couldn’t Switch Displays",
                     symbol: "exclamationmark.triangle", after: 0)
        }
        refresh()
    }

    /// Shows a message in Nokk's notch when Nokk is running and the laptop screen is on, else in the overlay.
    func announce(_ text: String, symbol: String, after delay: TimeInterval) {
        let nokk = !NSRunningApplication.runningApplications(withBundleIdentifier: "local.nokk").isEmpty
        guard nokk, Displays.active().contains(where: { CGDisplayIsBuiltin($0) != 0 }) else {
            return overlay.show(text, symbol: symbol, after: delay)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            DistributedNotificationCenter.default().postNotificationName(
                .init("local.mira.message"), object: nil,
                userInfo: ["text": text, "symbol": symbol], deliverImmediately: true)
        }
    }

    @objc func flip() { apply(Displays.next()) }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let connected = Displays.active().count > 1
        let now = Displays.matching()

        func add(_ title: String, _ action: Selector, _ layout: Layout? = nil,
                 key: String = "", enabled: Bool = true) -> NSMenuItem {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            i.representedObject = layout?.rawValue
            i.isEnabled = enabled
            i.keyEquivalentModifierMask = [.control, .option, .command]
            return i
        }

        _ = add("Switch Layout", #selector(flip), key: "d", enabled: connected)
        menu.addItem(.separator())
        for l in Layout.allCases {
            add(l.title, #selector(choose), l, key: l.key, enabled: Displays.origins(l) != nil)
                .state = now == l ? .on : .off
        }
        menu.addItem(.separator())
        for l in Layout.allCases {
            _ = add("Save Current as \(l.title)", #selector(save), l, enabled: connected)
        }
        menu.addItem(.separator())
        add("Open at Login", #selector(toggleLogin))
            .state = SMAppService.mainApp.status == .enabled ? .on : .off
        _ = add("Quit Mira", #selector(quit))
    }

    func layout(_ sender: NSMenuItem) -> Layout? {
        (sender.representedObject as? String).flatMap(Layout.init)
    }

    @objc func choose(_ sender: NSMenuItem) {
        if let l = layout(sender) { apply(l) }
    }

    @objc func save(_ sender: NSMenuItem) {
        guard let l = layout(sender) else { return }
        UserDefaults.standard.set(Displays.current(), forKey: l.rawValue)
        refresh()
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSSound.beep()
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    @objc func quit() { NSApp.terminate(nil) }
}

// MARK: - Entry point

switch CommandLine.arguments.dropFirst().first {
case "--status":
    print("layout: \(Displays.matching()?.rawValue ?? "none")")
    for id in Displays.active() {
        print(CGDisplayIsBuiltin(id) != 0 ? "laptop " : "monitor", CGDisplayBounds(id),
              CGDisplayIsMain(id) != 0 ? "main" : "")
    }
    print("login item enabled: \(SMAppService.mainApp.status == .enabled)")
case "--flip":
    exit(Displays.apply(Displays.next()) ? 0 : 1)
case "--save":
    guard let l = CommandLine.arguments.last.flatMap(Layout.init), Displays.active().count > 1 else {
        print("usage: Mira --save side|stacked (with the monitor connected)")
        exit(1)
    }
    UserDefaults.standard.set(Displays.current(), forKey: l.rawValue)
default:
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
