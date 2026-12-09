// Claude Switch menu-bar app: shows the active account, switches on click or ⌃⌥⌘S.
// All the real work is done by the `claude-switch` script; this is just a front end.
import Carbon.HIToolbox
import Cocoa

let home = FileManager.default.homeDirectoryForCurrentUser.path
let dir = home + "/.claude-switch"
let cli = home + "/.local/bin/claude-switch"

func current() -> String {
    ((try? String(contentsOfFile: dir + "/current", encoding: .utf8)) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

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

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var hotKey: EventHotKeyRef?

    func applicationDidFinishLaunching(_ note: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }

        // Global hotkey ⌃⌥⌘S → switch to the next account. Carbon hotkeys need no Accessibility permission.
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in runSwitch([]); return noErr }, 1, &spec, nil, nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(controlKey | optionKey | cmdKey),
                            EventHotKeyID(signature: 0x434C_5357, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }

    func refresh() {
        let c = current()
        item.button?.title = "✳︎ " + (c.isEmpty ? "—" : c)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let c = current()
        for p in profiles() {
            let mi = NSMenuItem(title: p, action: #selector(pick(_:)), keyEquivalent: "")
            mi.target = self
            mi.state = p == c ? .on : .off
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let next = NSMenuItem(title: "Switch to next account   ⌃⌥⌘S", action: #selector(next), keyEquivalent: "")
        next.target = self
        menu.addItem(next)
        menu.addItem(NSMenuItem(title: "Quit Claude Switch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc func pick(_ sender: NSMenuItem) { if sender.state != .on { runSwitch([sender.title]) } }
    @objc func next() { runSwitch([]) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)  // menu bar only, no Dock icon
app.run()
