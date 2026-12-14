// Claude Switch menu-bar app: shows the active account, switches on click or ⌃⌥⌘S.
// All the real work is done by the `claude-switch` script (path passed as the first argument).
import Carbon.HIToolbox
import Cocoa

let home = FileManager.default.homeDirectoryForCurrentUser.path
let dir = home + "/.claude-switch"
let cli = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : home + "/.local/bin/claude-switch"

func read(_ name: String) -> String {
    ((try? String(contentsOfFile: dir + "/" + name, encoding: .utf8)) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}
func appAccount() -> String { read("current") }
func cliAccount() -> String { let c = read("current-cli"); return c.isEmpty ? appAccount() : c }

func profiles() -> [String] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
    return names.filter { name in
        var isDir: ObjCBool = false
        return !name.hasPrefix(".")
            && FileManager.default.fileExists(atPath: dir + "/" + name, isDirectory: &isDir) && isDir.boolValue
    }.sorted()
}

func runSwitch(_ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: cli)
    p.arguments = args
    try? p.run()
}

/// Runs the script and returns its stdout (used for `usage --json`).
func output(_ args: [String]) -> Data {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: cli)
    p.arguments = args
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return Data() }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return data
}

struct Usage: Decodable {
    let name: String
    let five_hour: Int?
    let five_resets: Double?  // epoch seconds (live readings only)
    let week: Int?
    let week_resets: Double?
    let as_of: Double?        // epoch milliseconds
    let source: String?       // "live" (Anthropic) or "app" (desktop app history)
    var short: String { "\(pct(five_hour))·\(pct(week))" }
    var long: String {
        guard let t = as_of else { return "no usage seen yet" }
        var s = "5-hour \(pct(five_hour))" + (five_resets.map { " → \(clock($0))" } ?? "")
        s += " · week \(pct(week))" + (week_resets.map { " → \(clock($0))" } ?? "")
        return s + (source == "live" ? " · live \(clock(t / 1000))" : " · as of \(clock(t / 1000))")
    }
}
func pct(_ v: Int?) -> String { v.map { "\($0)%" } ?? "—" }
func clock(_ epoch: Double) -> String {
    let d = Date(timeIntervalSince1970: epoch), f = DateFormatter()
    f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "EEE HH:mm"
    return f.string(from: d)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var hotKey: EventHotKeyRef?
    var usage: [String: Usage] = [:]

    func applicationDidFinishLaunching(_ note: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
        pollUsage()
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.pollUsage() }

        // Global hotkey ⌃⌥⌘S → switch to the next account. Carbon hotkeys need no Accessibility permission.
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in runSwitch([]); return noErr }, 1, &spec, nil, nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(controlKey | optionKey | cmdKey),
                            EventHotKeyID(signature: 0x434C_5357, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }

    func refresh() {
        let a = appAccount(), c = cliAccount()
        var title = "✳︎ " + (a.isEmpty ? "—" : a)
        if let u = usage[a], u.as_of != nil { title += " " + u.short }  // 5-hour·week usage
        if c != a { title += " · ⌨ " + (c.isEmpty ? "—" : c) }       // terminal is on a different account
        item.button?.title = title
    }

    /// Every minute: read per-account usage, then let the script warn or auto-switch at the limits.
    func pollUsage() {
        DispatchQueue.global(qos: .utility).async {
            let rows = (try? JSONDecoder().decode([Usage].self, from: output(["usage", "--json"]))) ?? []
            _ = output(["auto", "tick"])
            DispatchQueue.main.async {
                self.usage = Dictionary(rows.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
                self.refresh()
            }
        }
    }

    func header(_ text: String) -> NSMenuItem {
        let mi = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        mi.isEnabled = false
        return mi
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let a = appAccount(), c = cliAccount(), all = profiles()
        menu.addItem(header("App + terminal"))
        for p in all {
            let mi = NSMenuItem(title: p, action: #selector(pick(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = p
            mi.state = (p == a && p == c) ? .on : (p == a ? .mixed : .off)
            let detail = usage[p]?.long ?? "no usage seen yet"
            let text = NSMutableAttributedString(string: p + "   ")
            text.append(NSAttributedString(string: detail, attributes: [
                .foregroundColor: NSColor.secondaryLabelColor,
                .font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
            ]))
            mi.attributedTitle = text
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        menu.addItem(header("Terminal only"))
        for p in all {
            let mi = NSMenuItem(title: p, action: #selector(pickCli(_:)), keyEquivalent: "")
            mi.target = self
            mi.state = p == c ? .on : .off
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let next = NSMenuItem(title: "Switch to next account   ⌃⌥⌘S", action: #selector(next), keyEquivalent: "")
        next.target = self
        menu.addItem(next)
        let best = NSMenuItem(title: "Switch to best account (most room left)", action: #selector(switchBest), keyEquivalent: "")
        best.target = self
        menu.addItem(best)
        let auto = NSMenuItem(title: "Auto-switch at usage limits", action: #selector(toggleAuto(_:)), keyEquivalent: "")
        auto.target = self
        auto.state = autoEnabled() ? .on : .off
        menu.addItem(auto)
        menu.addItem(NSMenuItem(title: "Quit Claude Switch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc func pick(_ sender: NSMenuItem) {
        if sender.state != .on, let name = sender.representedObject as? String { runSwitch([name]) }
    }
    @objc func pickCli(_ sender: NSMenuItem) { if sender.state != .on { runSwitch(["--cli", sender.title]) } }
    @objc func next() { runSwitch([]) }
    @objc func switchBest() { runSwitch(["best"]) }
    @objc func toggleAuto(_ sender: NSMenuItem) { runSwitch(["auto", sender.state == .on ? "off" : "on"]) }
    func autoEnabled() -> Bool {
        guard let d = try? Data(contentsOf: URL(fileURLWithPath: dir + "/.auto.json")),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return false }
        return o["enabled"] as? Bool ?? false
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)  // menu bar only, no Dock icon
app.run()
