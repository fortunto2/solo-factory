// approve: a macOS window that asks the human to allow one action, then Touch ID.
//
//   approve --title "Send to Jane Doe via Telegram?" --action "Send" < details.txt
//   approve --title "..." --action "Отправить" --cancel "Отмена" --hint "Потом Touch ID" < details.txt
//   echo '{"title": "...", "body": "...", "action": "Отправить"}' | approve --json
//
// Shows the details (stdin) in a scrollable window with two buttons. The action button then
// asks for Touch ID or the Mac password, so an agent that can click (computer use) still
// cannot approve: only the person at the Mac can. Closes itself after --timeout seconds
// (default 180) as a refusal.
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

let alert = NSAlert()
alert.messageText = req.title
alert.informativeText = req.hint ?? (req.auth ? "\(req.action) then asks for Touch ID or your password." : "")
alert.alertStyle = .warning
alert.icon = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: "approval")
alert.addButton(withTitle: req.action)
if let a = req.always { alert.addButton(withTitle: a) }
alert.addButton(withTitle: req.cancel)
alert.buttons.last!.keyEquivalent = "\u{1b}"  // Esc refuses; Return does not approve by accident
alert.buttons[0].keyEquivalent = ""

let box = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 314))
let note = NSTextField(frame: NSRect(x: 0, y: 0, width: 520, height: 24))
note.placeholderString = req.commentHint
box.addSubview(note)
let scroll = NSScrollView(frame: NSRect(x: 0, y: 34, width: 520, height: 280))
scroll.hasVerticalScroller = true
scroll.borderType = .bezelBorder
let text = NSTextView(frame: scroll.bounds)
text.isEditable = false
text.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
text.string = req.body
text.textContainerInset = NSSize(width: 6, height: 6)
text.autoresizingMask = [.width]
scroll.documentView = text
box.addSubview(scroll)
alert.accessoryView = box

app.activate(ignoringOtherApps: true)
alert.window.level = .floating
alert.window.hidesOnDeactivate = false  // clicking another app must not hide it
alert.window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]  // on every desktop
alert.window.center()

// While it waits: a shield in the menu bar, and the window brought back on top every 2 s,
// so swiping between desktops or clicking elsewhere never loses it.
let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
status.button?.image = NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "approval waiting")
status.button?.title = " ждёт"
status.button?.imagePosition = .imageLeading
let keepOnTop = Timer(timeInterval: 2, repeats: true) { _ in alert.window.orderFrontRegardless() }
RunLoop.main.add(keepOnTop, forMode: .common)
RunLoop.main.add(keepOnTop, forMode: .modalPanel)

/// A Notification Center banner with a sound, for when he is not looking at the screen.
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

DispatchQueue.main.asyncAfter(deadline: .now() + req.timeout) {
    NSApp.abortModal()
}
let answer = alert.runModal()
keepOnTop.invalidate()
NSStatusBar.system.removeStatusItem(status)
comment = note.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
if answer == .abort { finish(false, "timeout", 1) }
if answer == .alertFirstButtonReturn {
    scope = "once"
} else if req.always != nil && answer == .alertSecondButtonReturn {
    scope = "always"
} else {
    finish(false, "refused", 1)
}
if !req.auth { finish(true, "button", 0) }

let ctx = LAContext()
var err: NSError?
guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
    finish(false, "no-auth-available", 2)
}
let done = DispatchSemaphore(value: 0)
var ok = false
var how = "auth-failed"
let reason = req.title.count > 120 ? String(req.title.prefix(120)) : req.title
ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
    ok = success
    if success { how = "owner-auth" }  // Touch ID or the Mac password: the API does not say which
    done.signal()
}
// The callback arrives on a private queue; keep the run loop alive so the system sheet shows.
while done.wait(timeout: .now() + 0.05) == .timedOut {
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
}
ok ? finish(true, how, 0) : finish(false, how, 2)
