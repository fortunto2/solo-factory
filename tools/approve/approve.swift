// approve: a macOS window that asks the human to allow one action, then Touch ID.
//
//   approve --title "Send to Jane Doe via Telegram?" --action "Send" < details.txt
//   approve --title "..." --action "Отправить" --cancel "Отмена" --hint "Потом Touch ID" < details.txt
//   echo '{"title": "...", "body": "...", "action": "Отправить"}' | approve --json
//
// One window: the details (stdin), a comment field, the buttons, and Touch ID inside the same
// window (LAAuthenticationView) after a yes; the system password sheet only when Touch ID
// cannot be used (lid closed, no finger enrolled). An agent that can click (computer use)
// still cannot approve: only the person at the Mac can. Closes itself after --timeout
// seconds (default 180) as a refusal. Stays on every desktop and over full-screen apps, with
// a shield in the menu bar while it waits.
//
// Exit: 0 approved, 1 refused or timed out, 2 authentication failed, 3 no window possible.
// Stdout: one JSON line {"approved": bool, "how": "owner-auth|button|refused|timeout|auth-failed|...",
//   "scope": "once"|"always"|null, "comment": "<what he typed in the comment field>"}.
// --always "<label>" adds a second yes button; what "always" covers is the caller's to decide.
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
    var always: String? = nil        // a second yes button, "for good": the caller decides what that covers
    var commentHint = "Comment for the agent (optional)"
}

func parse() -> Request {
    var r = Request()
    var args = Array(CommandLine.arguments.dropFirst())
    var json = false
    while !args.isEmpty {
        let a = args.removeFirst()
        switch a {
        case "--title": r.title = args.isEmpty ? r.title : args.removeFirst()
        case "--action": r.action = args.isEmpty ? r.action : args.removeFirst()
        case "--cancel": r.cancel = args.isEmpty ? r.cancel : args.removeFirst()
        case "--hint": r.hint = args.isEmpty ? r.hint : args.removeFirst()
        case "--timeout": r.timeout = Double(args.isEmpty ? "" : args.removeFirst()) ?? r.timeout
        case "--no-auth": r.auth = false
        case "--no-notify": r.notify = false
        case "--always": r.always = args.isEmpty ? r.always : args.removeFirst()
        case "--comment-hint": r.commentHint = args.isEmpty ? r.commentHint : args.removeFirst()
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
    } else {
        r.body = input
    }
    return r
}

/// Every answer goes to ~/.solo/approve.jsonl too: the caller's own log can be skipped or
/// edited, this one shows how often windows were raised and refused (approval fatigue).
var scope: String? = nil
var comment = ""

func jsonString(_ s: String) -> String {
    let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
    let a = String(data: d, encoding: .utf8) ?? "[\"\"]"
    return String(a.dropFirst().dropLast())
}

func audit(_ approved: Bool, _ how: String) {
    let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".solo")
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

let req = parse()
let app = NSApplication.shared
// .accessory, not .regular: only an agent-style app may put a window over another app's
// full-screen space (measured: with a Dock icon the window stayed behind full-screen Orca).
app.setActivationPolicy(.accessory)

let W: CGFloat = 540, H: CGFloat = 520, pad: CGFloat = 18
let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: W, height: H),
                    styleMask: [.titled], backing: .buffered, defer: false)
panel.title = "Подтверждение"
panel.level = .floating
panel.hidesOnDeactivate = false  // clicking another app must not hide it
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]  // on every desktop
let root = panel.contentView!

func label(_ text: String, _ font: NSFont, _ y: CGFloat, _ h: CGFloat) {
    let l = NSTextField(wrappingLabelWithString: text)
    l.font = font
    l.frame = NSRect(x: pad + 54, y: y, width: W - 2 * pad - 54, height: h)
    root.addSubview(l)
}
let icon = NSImageView(frame: NSRect(x: pad, y: H - pad - 44, width: 44, height: 44))
icon.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: "approval")
icon.symbolConfiguration = .init(pointSize: 34, weight: .regular)
root.addSubview(icon)
label(req.title, .boldSystemFont(ofSize: 14), H - pad - 20, 20)
label(req.hint ?? (req.auth ? "\(req.action): then Touch ID in this window." : ""), .systemFont(ofSize: 12), H - pad - 44, 18)

let scroll = NSScrollView(frame: NSRect(x: pad, y: 150, width: W - 2 * pad, height: H - 150 - pad - 56))
scroll.hasVerticalScroller = true
scroll.borderType = .bezelBorder
let text = NSTextView(frame: scroll.bounds)
text.isEditable = false
text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
text.string = req.body
text.textContainerInset = NSSize(width: 6, height: 6)
text.autoresizingMask = [.width]
scroll.documentView = text
root.addSubview(scroll)

let note = NSTextField(frame: NSRect(x: pad, y: 112, width: W - 2 * pad, height: 26))
note.placeholderString = req.commentHint
root.addSubview(note)

// Touch ID lives here, hidden until a yes.
let ctx = LAContext()
let sensor = LAAuthenticationView(context: ctx, controlSize: .regular)
sensor.frame = NSRect(x: pad, y: 62, width: 36, height: 36)
sensor.isHidden = true
root.addSubview(sensor)
let touchNote = NSTextField(labelWithString: "")
touchNote.frame = NSRect(x: pad + 46, y: 70, width: W - 2 * pad - 46, height: 20)
touchNote.font = .systemFont(ofSize: 13, weight: .medium)
root.addSubview(touchNote)

extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

final class Target: NSObject {
    var buttons: [NSButton] = []
    @objc func no(_ b: NSButton) { comment = note.stringValue.trimmed; finish(false, "refused", 1) }
    @objc func once(_ b: NSButton) { yes("once") }
    @objc func always(_ b: NSButton) { yes("always") }

    func yes(_ s: String) {
        scope = s
        comment = note.stringValue.trimmed
        if !req.auth { finish(true, "button", 0) }
        buttons.forEach { $0.isEnabled = $0 === buttons.last }  // "no" stays possible
        note.isEditable = false
        var err: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            sensor.isHidden = false
            touchNote.stringValue = "Приложите палец к Touch ID"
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
var x = W - pad
var specs: [(String, Selector)] = [(req.action, #selector(Target.once(_:)))]
if let a = req.always { specs.append((a, #selector(Target.always(_:)))) }
specs.append((req.cancel, #selector(Target.no(_:))))
for (title, sel) in specs {
    let b = NSButton(title: title, target: target, action: sel)
    b.bezelStyle = .rounded
    b.sizeToFit()
    b.frame.size.width += 16
    x -= b.frame.width
    b.frame.origin = NSPoint(x: x, y: pad)
    x -= 8
    root.addSubview(b)
    target.buttons.append(b)
}
target.buttons.last!.keyEquivalent = "\u{1b}"  // Esc refuses; Return approves nothing

// While it waits: a shield in the menu bar, the window brought back on top every 2 s, and a
// notification with a sound, so swiping desktops or clicking elsewhere never loses it.
let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
status.button?.image = NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "approval waiting")
status.button?.title = " ждёт"
status.button?.imagePosition = .imageLeading
Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in panel.orderFrontRegardless() }
Timer.scheduledTimer(withTimeInterval: req.timeout, repeats: false) { _ in
    comment = note.stringValue.trimmed
    finish(false, "timeout", 1)
}

/// Through osascript: a bare binary has no bundle id for UserNotifications.
func notify(_ title: String, _ subtitle: String) {
    let esc = { (x: String) in x.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", "display notification \"\(esc(subtitle))\" with title \"\(esc(title))\" sound name \"Glass\""]
    try? p.run()
}
if req.notify {
    notify("Нужно подтверждение", req.title + ". Окно на любом рабочем столе, щит в строке меню")
}

panel.center()
app.activate(ignoringOtherApps: true)
panel.makeKeyAndOrderFront(nil)
app.run()
