// approve: a macOS window that asks the human to allow one action, then Touch ID in it.
//
//   approve --title "Send to Jane Doe via Telegram?" --action "Send" < text.txt
//   approve --title "..." --action "Да, сейчас" --always "Да, всегда для Jane" --cancel "Нет" \
//           --meta "Кому=Jane Doe" --meta "Канал=telegram -> @jane" --kind send < text.txt
//   echo '{"title": "...", "body": "...", "meta": [["Кому", "Jane"]]}' | approve --json
//
// One window: who asked (the agent's process chain and folder, filled in by the tool itself),
// the caller's facts as a table (--meta), the text, a comment field and the buttons. After a
// yes, Touch ID appears in the button row of the same window; the system password sheet only
// when Touch ID cannot be used (lid closed, no finger). An agent that can click (computer
// use) still cannot approve: only the person at the Mac can. Closes itself after --timeout
// seconds (default 180) as a refusal. Stays on every desktop and over full-screen apps, comes
// back on top every 2 s, shows a shield in the menu bar while it waits, plays a quiet sound.
//
// Settings (optional) in ~/.solo/approve.json:
//   {"sound": "Tink" | "off", "volume": 0.25, "notify": true}
//
// Exit: 0 approved, 1 refused or timed out, 2 authentication failed or cancelled.
// Stdout: one JSON line {"approved": bool, "how": "touch-id|owner-auth|button|refused|timeout|...",
//   "scope": "once"|"always"|null, "comment": "<what he typed in the comment field>"}.
// --always "<label>" adds a second yes button; what "always" covers is the caller's to decide.
// Every answer is also appended to ~/.solo/approve.jsonl.
//
// Build: make approve-install in solo-factory (swiftc -O tools/approve/approve.swift -o ~/.solo/bin/approve)
// The rule this serves: rules/harness-sensors.md, "Outbound to people".

import AppKit
import Foundation
import LocalAuthentication
import LocalAuthenticationEmbeddedUI

struct Request {
    var title = "Confirm"
    var body = ""
    var action = "Allow"
    var cancel = "Cancel"
    var hint: String? = nil
    var timeout: Double = 180
    var auth = true
    var notify = true
    var sound = true
    var always: String? = nil  // a second yes button, "for good": the caller decides what that covers
    var commentHint = "Comment for the agent (optional)"
    var meta: [(String, String)] = []
    var kind = "action"  // send | delete | unsubscribe | action: the colour of the stripe
}

func parse() -> Request {
    var r = Request()
    var args = Array(CommandLine.arguments.dropFirst())
    var json = false
    func next(_ d: String?) -> String? { args.isEmpty ? d : args.removeFirst() }
    while !args.isEmpty {
        switch args.removeFirst() {
        case "--title": r.title = next(r.title)!
        case "--action": r.action = next(r.action)!
        case "--cancel": r.cancel = next(r.cancel)!
        case "--hint": r.hint = next(r.hint)
        case "--timeout": r.timeout = Double(next("") ?? "") ?? r.timeout
        case "--no-auth": r.auth = false
        case "--no-notify": r.notify = false
        case "--no-sound": r.sound = false
        case "--always": r.always = next(r.always)
        case "--comment-hint": r.commentHint = next(r.commentHint)!
        case "--kind": r.kind = next(r.kind)!
        case "--meta":
            let kv = next("") ?? ""
            if let i = kv.firstIndex(of: "=") {
                r.meta.append((String(kv[..<i]), String(kv[kv.index(after: i)...])))
            }
        case "--json": json = true
        default: break
        }
    }
    let input = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? ""
    if json, let d = input.data(using: .utf8),
       let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
        r.title = o["title"] as? String ?? r.title
        r.body = o["body"] as? String ?? ""
        r.action = o["action"] as? String ?? r.action
        r.timeout = o["timeout"] as? Double ?? r.timeout
        for pair in o["meta"] as? [[String]] ?? [] where pair.count == 2 { r.meta.append((pair[0], pair[1])) }
    } else {
        r.body = input
    }
    return r
}

let home = FileManager.default.homeDirectoryForCurrentUser
let settings: [String: Any] = {
    guard let d = try? Data(contentsOf: home.appendingPathComponent(".solo/approve.json")),
          let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
    return o
}()

/// Who asked: the process chain above this one (claude › python3 …) and the folder it ran in.
func requester() -> (String, String) {
    var names: [String] = []
    var pid = getppid()
    for _ in 0..<5 where pid > 1 {
        let p = Process()
        let out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-o", "ppid=,comm=", "-p", String(pid)]
        p.standardOutput = out
        guard (try? p.run()) != nil else { break }
        p.waitUntilExit()
        let line = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2, let pp = Int32(parts[0]) else { break }
        let name = (parts[1] as NSString).lastPathComponent
        if !["zsh", "bash", "sh", "make", "uv", "env", "login", "python3", "python"].contains(name) { names.append(name) }
        pid = pp
    }
    var cwd = FileManager.default.currentDirectoryPath
    if cwd.hasPrefix(home.path) { cwd = "~" + cwd.dropFirst(home.path.count) }
    return (names.reversed().joined(separator: " › "), cwd)
}

let req = parse()
var scope: String? = nil
var comment = ""

func jsonString(_ s: String) -> String {
    let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
    let a = String(data: d, encoding: .utf8) ?? "[\"\"]"
    return String(a.dropFirst().dropLast())
}

/// Every answer goes to ~/.solo/approve.jsonl too: the caller's own log can be skipped or
/// edited, this one shows how often windows were raised and refused (approval fatigue).
func audit(_ approved: Bool, _ how: String) {
    let dir = home.appendingPathComponent(".solo")
    let url = dir.appendingPathComponent("approve.jsonl")
    let row: [String: Any] = ["ts": Date().timeIntervalSince1970, "title": req.title,
                              "approved": approved, "how": how, "parent": getppid(),
                              "scope": scope ?? NSNull(), "comment": comment]
    guard let data = try? JSONSerialization.data(withJSONObject: row),
          var line = String(data: data, encoding: .utf8) else { return }
    line += "\n"
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    if let h = try? FileHandle(forWritingTo: url) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.write(to: url, atomically: true, encoding: .utf8)
    }
}

func finish(_ approved: Bool, _ how: String, _ code: Int32) -> Never {
    audit(approved, how)
    let sc = scope.map(jsonString) ?? "null"
    print("{\"approved\": \(approved), \"how\": \"\(how)\", \"scope\": \(sc), \"comment\": \(jsonString(comment))}")
    exit(code)
}

extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

// ---- the window ------------------------------------------------------------------------

let app = NSApplication.shared
// .accessory, not .regular: only an agent-style app may put a window over another app's
// full-screen space (measured: with a Dock icon the window stayed behind full-screen Orca).
app.setActivationPolicy(.accessory)

let W: CGFloat = 560
let accent: NSColor = ["send": .systemOrange, "delete": .systemRed, "unsubscribe": .systemPurple][req.kind] ?? .systemBlue

func text(_ s: String, _ font: NSFont, _ color: NSColor = .labelColor, wrap: Bool = true) -> NSTextField {
    let l = wrap ? NSTextField(wrappingLabelWithString: s) : NSTextField(labelWithString: s)
    l.font = font
    l.textColor = color
    l.isSelectable = true
    return l
}
func fixed(_ v: NSView, w: CGFloat? = nil, h: CGFloat? = nil) -> NSView {
    v.translatesAutoresizingMaskIntoConstraints = false
    if let w { v.widthAnchor.constraint(equalToConstant: w).isActive = true }
    if let h { v.heightAnchor.constraint(equalToConstant: h).isActive = true }
    return v
}

// Header: a coloured shield, the title, the hint.
let icon = NSImageView(image: NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "approval")!)
icon.symbolConfiguration = .init(pointSize: 30, weight: .regular)
icon.contentTintColor = accent
let heading = NSStackView(views: [
    text(req.title, .boldSystemFont(ofSize: 15)),
    text(req.hint ?? (req.auth ? "\(req.action): then Touch ID in this window." : ""), .systemFont(ofSize: 12), .secondaryLabelColor),
])
heading.orientation = .vertical
heading.alignment = .leading
heading.spacing = 2
let header = NSStackView(views: [fixed(icon, w: 40, h: 40), heading])
header.alignment = .centerY
header.spacing = 12

// Facts: who asked (measured here, not told by the caller), then the caller's table.
let (chain, cwd) = requester()
var rows: [(String, String)] = [("Запросил", chain.isEmpty ? "?" : chain), ("Папка", cwd)]
rows += req.meta
let grid = NSGridView(views: rows.map { k, v in
    [text(k, .systemFont(ofSize: 12, weight: .semibold), .secondaryLabelColor, wrap: false),
     text(v, .monospacedSystemFont(ofSize: 12, weight: .regular))]
})
grid.rowSpacing = 3
grid.columnSpacing = 12
grid.column(at: 0).xPlacement = .trailing
grid.column(at: 1).width = W - 2 * 20 - 110
grid.row(at: 1).bottomPadding = 6  // a gap between "who asked" and "what for"

// The text itself, in a box of its own.
let scroll = NSScrollView()
scroll.hasVerticalScroller = true
scroll.borderType = .bezelBorder
let body = NSTextView()
body.isEditable = false
body.font = .systemFont(ofSize: 14)
body.string = req.body
body.textContainerInset = NSSize(width: 8, height: 8)
body.autoresizingMask = [.width]
body.isVerticallyResizable = true
scroll.documentView = body
let lines = max(2, min(12, req.body.split(separator: "\n", omittingEmptySubsequences: false).count + req.body.count / 70))
_ = fixed(scroll, w: W - 40, h: CGFloat(lines) * 19 + 20)

let note = NSTextField()
note.placeholderString = req.commentHint
_ = fixed(note, w: W - 40, h: 26)

// Bottom row: Touch ID (hidden until a yes) on the left, the buttons on the right.
let ctx = LAContext()
let sensor = LAAuthenticationView(context: ctx, controlSize: .small)
sensor.isHidden = true
let touchNote = text("", .systemFont(ofSize: 13, weight: .medium), wrap: false)
let spacer = NSView()
spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

final class Target: NSObject {
    var yesButtons: [NSButton] = []
    @objc func no(_ b: NSButton) { comment = note.stringValue.trimmed; finish(false, "refused", 1) }
    @objc func once(_ b: NSButton) { yes("once") }
    @objc func always(_ b: NSButton) { yes("always") }

    func yes(_ s: String) {
        scope = s
        comment = note.stringValue.trimmed
        if !req.auth { finish(true, "button", 0) }
        yesButtons.forEach { $0.isHidden = true }  // "no" stays possible
        note.isEditable = false
        var err: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            sensor.isHidden = false
            touchNote.stringValue = s == "always" ? "Touch ID: да, всегда" : "Touch ID: да, сейчас"
            ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: req.title) { ok, e in
                DispatchQueue.main.async {
                    if ok { finish(true, "touch-id", 0) }
                    self.password(after: (e as? LAError)?.code)
                }
            }
        } else {
            password(after: nil)
        }
    }

    /// Touch ID could not be used or failed: the system password sheet, never a silent yes.
    func password(after code: LAError.Code?) {
        if code == .userCancel || code == .appCancel || code == .systemCancel { finish(false, "auth-cancelled", 2) }
        sensor.isHidden = true
        touchNote.stringValue = "Введите пароль Mac в системном окне"
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: req.title) { ok, _ in
            DispatchQueue.main.async { ok ? finish(true, "owner-auth", 0) : finish(false, "auth-failed", 2) }
        }
    }
}

let target = Target()
func button(_ title: String, _ sel: Selector) -> NSButton {
    let b = NSButton(title: title, target: target, action: sel)
    b.bezelStyle = .rounded
    b.controlSize = .large
    return b
}
let noButton = button(req.cancel, #selector(Target.no(_:)))
noButton.keyEquivalent = "\u{1b}"  // Esc refuses; Return approves nothing
var bottom: [NSView] = [fixed(sensor, w: 26, h: 26), touchNote, spacer, noButton]
if let a = req.always {
    let b = button(a, #selector(Target.always(_:)))
    target.yesButtons.append(b)
    bottom.append(b)
}
let yesNow = button(req.action, #selector(Target.once(_:)))
yesNow.contentTintColor = accent
target.yesButtons.append(yesNow)
bottom.append(yesNow)
let buttons = NSStackView(views: bottom)
buttons.spacing = 8
buttons.alignment = .centerY
_ = fixed(buttons, w: W - 40)

let stack = NSStackView(views: [header, grid, scroll, note, buttons])
stack.orientation = .vertical
stack.alignment = .leading
stack.spacing = 14
stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
stack.setCustomSpacing(18, after: grid)

// A thin coloured stripe on the left edge: the kind of action at a glance.
let stripe = NSView()
stripe.wantsLayer = true
stripe.layer?.backgroundColor = accent.cgColor

let content = NSView()
for v in [stack, stripe] { v.translatesAutoresizingMaskIntoConstraints = false; content.addSubview(v) }
NSLayoutConstraint.activate([
    stack.leadingAnchor.constraint(equalTo: content.leadingAnchor), stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
    stack.topAnchor.constraint(equalTo: content.topAnchor), stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    stripe.leadingAnchor.constraint(equalTo: content.leadingAnchor), stripe.topAnchor.constraint(equalTo: content.topAnchor),
    stripe.bottomAnchor.constraint(equalTo: content.bottomAnchor), stripe.widthAnchor.constraint(equalToConstant: 4),
    content.widthAnchor.constraint(equalToConstant: W),
])

let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: W, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
panel.title = "Подтверждение"
panel.contentView = content
panel.level = .floating
panel.hidesOnDeactivate = false  // clicking another app must not hide it
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]  // on every desktop
content.layoutSubtreeIfNeeded()
panel.setContentSize(content.fittingSize)

// While it waits: a shield in the menu bar, the window back on top every 2 s, a quiet sound
// and a silent banner, so swiping desktops or clicking elsewhere never loses it.
let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
status.button?.image = NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "approval waiting")
status.button?.title = " ждёт"
status.button?.imagePosition = .imageLeading
Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in panel.orderFrontRegardless() }
Timer.scheduledTimer(withTimeInterval: req.timeout, repeats: false) { _ in
    comment = note.stringValue.trimmed
    finish(false, "timeout", 1)
}

let soundName = settings["sound"] as? String ?? "Tink"
if req.sound && soundName != "off", let s = NSSound(named: NSSound.Name(soundName)) {
    s.volume = Float(settings["volume"] as? Double ?? 0.25)
    s.play()
}
/// A banner without sound (the window plays its own, quieter). Through osascript: a bare
/// binary has no bundle id for UserNotifications.
func notify(_ title: String, _ subtitle: String) {
    let esc = { (x: String) in x.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", "display notification \"\(esc(subtitle))\" with title \"\(esc(title))\""]
    try? p.run()
}
if req.notify && (settings["notify"] as? Bool ?? true) {
    notify("Нужно подтверждение", req.title + ". Окно на любом рабочем столе, щит в строке меню")
}

panel.center()
app.activate(ignoringOtherApps: true)
panel.makeKeyAndOrderFront(nil)
panel.makeFirstResponder(nil)  // focus on nothing: a stray Return types nowhere and approves nothing
app.run()
