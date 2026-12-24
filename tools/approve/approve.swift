// approve: a macOS window that asks the human to allow one action, then Touch ID in it.
//
//   approve --title "Send to Jane Doe via Telegram?" --action "Send" < text.txt
//   approve --title "..." --action "Да, сейчас" --always "Да, всегда для Jane" --cancel "Нет" \
//           --meta "!Кому=Jane Doe" --meta "#Канал=telegram" --meta "~Лимиты=0/3" --level yellow < text.txt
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
//   {"sound": "Tink" | "off", "sound_yes": "Glass", "sound_no": "Bottle", "volume": 0.25, "notify": true}
//   ("off" for sound silences all three; sound_yes/sound_no take any name in /System/Library/Sounds)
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
import CryptoKit
import Foundation
import LocalAuthentication
import LocalAuthenticationEmbeddedUI

struct Request {
    var title = "Confirm"
    var body = ""
    var action = "Allow"
    var cancel = "Cancel"
    var hint: String? = nil
    var timeout: Double = settings["timeout"] as? Double ?? 180
    var auth = true
    var notify = true
    var sound = true
    var always: String? = nil  // a second yes button, "for good": the caller decides what that covers
    var commentHint = "Comment for the agent (optional)"
    var meta: [(String, String)] = []
    var kind = "action"  // send | delete | unsubscribe | action
    var level: String? = nil  // green | yellow | red: how much attention it needs (the window's colour)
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
        case "--level": r.level = next(r.level)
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
        r.level = o["level"] as? String ?? r.level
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

if CommandLine.arguments.dropFirst().first == "--log" {
    printLog(Int(CommandLine.arguments.dropFirst(2).first ?? "") ?? 30)
    exit(0)
}
let req = parse()
let shownAt0 = Date()
var remote: Process?  // the second answerer (a phone), while it is being asked
var scope: String? = nil
var comment = ""

func jsonString(_ s: String) -> String {
    let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
    let a = String(data: d, encoding: .utf8) ?? "[\"\"]"
    return String(a.dropFirst().dropLast())
}

/// Every answer goes to ~/.solo/approve.jsonl too: the caller's own log can be skipped or
/// edited, this one shows how often windows were raised and refused (approval fatigue), and
/// what each one was about: the facts shown (to, subject, channel…), who asked, from where,
/// and the text as a hash and a length, never the text itself.
func auditRow(_ approved: Bool, _ how: String) -> [String: Any] {
    var facts: [String: String] = [:]
    for (k, v) in req.meta {
        let key = k.hasPrefix("!") || k.hasPrefix("#") || k.hasPrefix("~") ? String(k.dropFirst()) : k
        facts[key] = v
    }
    let sha = SHA256.hash(data: Data(req.body.utf8)).map { String(format: "%02x", $0) }.joined()
    let (who, dir) = requester()
    return ["ts": Date().timeIntervalSince1970, "title": req.title, "approved": approved, "how": how,
            "scope": scope ?? NSNull(), "comment": comment, "kind": req.kind, "level": req.level ?? NSNull(),
            "facts": facts, "requester": who, "cwd": dir, "parent": getppid(),
            "body_sha256": String(sha.prefix(16)), "body_chars": req.body.count,
            "waited_s": Int(Date().timeIntervalSince(shownAt0))]
}

func appendLine(_ url: URL, _ obj: Any) {
    guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
          var line = String(data: data, encoding: .utf8) else { return }
    line += "\n"
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    if let h = try? FileHandle(forWritingTo: url) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.write(to: url, atomically: true, encoding: .utf8)
    }
}

/// The same answer as an OpenTelemetry span (OTLP/JSON), the shape our Rust agents already
/// send (sgr-agent `telemetry`: tracing + OTLP/HTTP, Phoenix locally): start = window shown,
/// end = answer. Always appended to ~/.solo/otel/approve.jsonl, which the Collector's
/// otlpjsonfile receiver reads; also POSTed to an OTLP/HTTP endpoint when one is set
/// (OTEL_EXPORTER_OTLP_TRACES_ENDPOINT, OTEL_EXPORTER_OTLP_ENDPOINT + /v1/traces, or
/// "otlp_endpoint" in ~/.solo/approve.json, e.g. Phoenix on http://localhost:6006), with
/// OTEL_EXPORTER_OTLP_HEADERS ("k=v,k2=v2"). At most 1.5 s; a failure is ignored.
func otlp(_ row: [String: Any]) {
    func attr(_ k: String, _ v: Any) -> [String: Any] {
        switch v {
        case let b as Bool: return ["key": k, "value": ["boolValue": b]]
        case let i as Int: return ["key": k, "value": ["intValue": String(i)]]
        default: return ["key": k, "value": ["stringValue": "\(v)"]]
        }
    }
    func hex(_ n: Int) -> String { (0..<n).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined() }
    var attrs: [[String: Any]] = []
    for k in ["approved", "how", "scope", "kind", "level", "requester", "cwd", "comment", "body_sha256", "body_chars", "waited_s"] {
        if let v = row[k], !(v is NSNull), "\(v)" != "" { attrs.append(attr("approve.\(k)", v)) }
    }
    for (k, v) in (row["facts"] as? [String: String] ?? [:]).sorted(by: { $0.key < $1.key }) {
        attrs.append(attr("approve.fact.\(k)", v))
    }
    attrs.append(attr("openinference.span.kind", "TOOL"))
    let approved = row["approved"] as? Bool ?? false
    let end = String(Int64((row["ts"] as? Double ?? 0) * 1e9))
    let start = String(Int64(shownAt0.timeIntervalSince1970 * 1e9))
    let payload: [String: Any] = ["resourceSpans": [[
        "resource": ["attributes": [attr("service.name", "solo-approve"), attr("host.name", Host.current().localizedName ?? "")]],
        "scopeSpans": [["scope": ["name": "solo.approve"], "spans": [[
            "traceId": hex(16), "spanId": hex(8), "name": "approve \(req.kind): \(req.title)", "kind": 1,
            "startTimeUnixNano": start, "endTimeUnixNano": end, "attributes": attrs,
            "status": approved ? ["code": 1] : ["code": 0, "message": "not approved: \(row["how"] ?? "")"]]]]]]]]
    appendLine(home.appendingPathComponent(".solo/otel/approve.jsonl"), payload)

    let env = ProcessInfo.processInfo.environment
    var endpoint = env["OTEL_EXPORTER_OTLP_TRACES_ENDPOINT"]
    if endpoint == nil, let base = env["OTEL_EXPORTER_OTLP_ENDPOINT"] ?? settings["otlp_endpoint"] as? String {
        endpoint = base.hasSuffix("/v1/traces") ? base : base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/v1/traces"
    }
    guard let e = endpoint, let url = URL(string: e),
          let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
    var r = URLRequest(url: url, timeoutInterval: 1.5)
    r.httpMethod = "POST"
    r.httpBody = body
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    for pair in (env["OTEL_EXPORTER_OTLP_HEADERS"] ?? "").split(separator: ",") {
        let kv = pair.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
        if kv.count == 2 { r.setValue(kv[1].removingPercentEncoding ?? kv[1], forHTTPHeaderField: kv[0]) }
    }
    let done = DispatchSemaphore(value: 0)
    URLSession.shared.dataTask(with: r) { _, _, _ in done.signal() }.resume()
    _ = done.wait(timeout: .now() + 1.6)
}

func audit(_ approved: Bool, _ how: String) {
    let row = auditRow(approved, how)
    appendLine(home.appendingPathComponent(".solo/approve.jsonl"), row)
    otlp(row)
}

/// `approve --log [N]`: the last N answers, and the calls a standing policy let through
/// without a window (~/.solo/approve-policy.jsonl), oldest first.
func printLog(_ n: Int) {
    var rows: [(Double, String)] = []
    func lines(_ name: String) -> [[String: Any]] {
        let text = (try? String(contentsOf: home.appendingPathComponent(name), encoding: .utf8)) ?? ""
        return text.split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }
    let fmt = DateFormatter()
    fmt.dateFormat = "dd.MM HH:mm"
    for r in lines(".solo/approve.jsonl") {
        let ts = r["ts"] as? Double ?? 0
        let ok = r["approved"] as? Bool ?? false
        let facts = r["facts"] as? [String: String] ?? [:]
        let pick = ["Кому", "to", "recipients", "email", "segment", "Получатель"].compactMap { facts[$0] }.first ?? ""
        let subj = ["subject", "Тема"].compactMap { facts[$0] }.first.map { " «\($0)»" } ?? ""
        let rule = facts["Правило"].map { " [\($0.prefix(40))]" } ?? ""
        var line = "\(fmt.string(from: Date(timeIntervalSince1970: ts)))  \(ok ? "да " : "нет")  \((r["how"] as? String ?? "").padding(toLength: 10, withPad: " ", startingAt: 0))"
        line += " \(r["title"] as? String ?? "")"
        if !pick.isEmpty { line += " → \(pick)" }
        line += subj + rule
        if let who = r["requester"] as? String, !who.isEmpty { line += "  · \(who)" }
        if let dir = r["cwd"] as? String, !dir.isEmpty { line += " · \(dir)" }
        if let c = r["comment"] as? String, !c.isEmpty { line += "  // \(c)" }
        rows.append((ts, line))
    }
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
    for r in lines(".solo/approve-policy.jsonl") {
        let at = (r["at"] as? String).flatMap { iso.date(from: $0) } ?? Date(timeIntervalSince1970: 0)
        let to = (r["to"] as? [String] ?? []).joined(separator: ", ")
        rows.append((at.timeIntervalSince1970, "\(fmt.string(from: at))  да   policy     \(r["tool"] as? String ?? "") → \(to.isEmpty ? "*" : to)  [\(r["policy"] as? String ?? "")]"))
    }
    for (_, l) in rows.sorted(by: { $0.0 < $1.0 }).suffix(n) { print(l) }
}

/// The answer is heard as well as seen: a bright chime for yes, a dull one for no, nothing on a
/// timeout (nobody was there). Waits for the sound, at most 0.7 s, so exit does not cut it.
func answerSound(_ approved: Bool, _ how: String) {
    guard req.sound, (settings["sound"] as? String) != "off", how != "timeout" else { return }
    let name = approved ? (settings["sound_yes"] as? String ?? "Glass") : (settings["sound_no"] as? String ?? "Bottle")
    guard name != "off", let s = NSSound(named: NSSound.Name(name)) else { return }
    s.volume = Float(settings["volume"] as? Double ?? 0.25)
    s.play()
    Thread.sleep(forTimeInterval: min(s.duration, 0.7))
}

func finish(_ approved: Bool, _ how: String, _ code: Int32) -> Never {
    if let asked = remote, asked.isRunning { asked.terminate() }  // answered here: the phone's card goes away
    remote = nil
    audit(approved, how)
    answerSound(approved, how)
    let sc = scope.map(jsonString) ?? "null"
    print("{\"approved\": \(approved), \"how\": \"\(how)\", \"scope\": \(sc), \"comment\": \(jsonString(comment))}")
    exit(code)
}

extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

// ---- the window ------------------------------------------------------------------------
//
// Reading order: who it goes to (large), the message itself on white in the attention
// colour's frame (the focus), where we know them from and the badges (channel, their time,
// policy), then details in small grey, then who asked in the smallest type. A --meta key starting
// with "!" is primary (large), "#" a badge, "~" minor (small grey), else a normal row.
// --level green|yellow|red tints the whole window by how much attention it needs.
//
// Keys: ←/→ choose a button, Return presses it, Esc is "no", Tab goes to the comment.
// Touch ID listens from the moment the window opens: a finger is a yes, with the scope of
// the selected yes button ("now" unless "always" is selected). Nothing else approves.

let app = NSApplication.shared
// .accessory, not .regular: only an agent-style app may put a window over another app's
// full-screen space (measured: with a Dock icon the window stayed behind full-screen Orca).
app.setActivationPolicy(.accessory)

let W: CGFloat = 580
let inner = W - 40
// Attention level: green (routine), yellow (look), red (read it twice). Without --level it
// follows the kind: a deletion is red, anything else yellow.
let level = req.level ?? (req.kind == "delete" ? "red" : "yellow")
let accent: NSColor = ["green": .systemGreen, "yellow": .systemYellow, "red": .systemRed][level] ?? .systemYellow
let levelName = ["green": "внимание: низкое", "yellow": "внимание: среднее", "red": "внимание: высокое"][level] ?? level

func text(_ s: String, _ font: NSFont, _ color: NSColor = .labelColor, wrap: Bool = true) -> NSTextField {
    let l = wrap ? NSTextField(wrappingLabelWithString: s) : NSTextField(labelWithString: s)
    l.font = font
    l.textColor = color
    l.isSelectable = true
    if wrap { l.preferredMaxLayoutWidth = inner }
    return l
}
func fixed<V: NSView>(_ v: V, w: CGFloat? = nil, h: CGFloat? = nil) -> V {
    v.translatesAutoresizingMaskIntoConstraints = false
    if let w { v.widthAnchor.constraint(equalToConstant: w).isActive = true }
    if let h { v.heightAnchor.constraint(equalToConstant: h).isActive = true }
    return v
}
func vstack(_ views: [NSView], _ spacing: CGFloat) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = .vertical
    s.alignment = .leading
    s.spacing = spacing
    return s
}
/// A rounded label: the facts a glance should catch (channel, their time, policy).
func badge(_ s: String, _ color: NSColor) -> NSView {
    let l = text(s, .systemFont(ofSize: 12, weight: .medium), color, wrap: false)
    let box = NSView()
    box.wantsLayer = true
    box.layer?.cornerRadius = 6
    box.layer?.backgroundColor = color.withAlphaComponent(0.16).cgColor
    l.translatesAutoresizingMaskIntoConstraints = false
    box.addSubview(l)
    NSLayoutConstraint.activate([
        l.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 8),
        l.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -8),
        l.topAnchor.constraint(equalTo: box.topAnchor, constant: 3),
        l.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -3),
    ])
    return box
}
func grid(_ rows: [(String, String)], _ size: CGFloat, _ color: NSColor) -> NSGridView {
    let g = NSGridView(views: rows.map { k, v in
        [text(k, .systemFont(ofSize: size, weight: .medium), .tertiaryLabelColor, wrap: false),
         text(v, .systemFont(ofSize: size), color)]
    })
    g.rowSpacing = 2
    g.columnSpacing = 10
    g.column(at: 0).xPlacement = .trailing
    g.column(at: 1).width = inner - 110
    return g
}

// Sort the caller's facts by weight.
var primary: [(String, String)] = [], normal: [(String, String)] = [], minor: [(String, String)] = []
var badges: [(String, String)] = []
for (k, v) in req.meta {
    if k.hasPrefix("!") { primary.append((String(k.dropFirst()), v)) }
    else if k.hasPrefix("~") { minor.append((String(k.dropFirst()), v)) }
    else if k.hasPrefix("#") { badges.append((String(k.dropFirst()), v)) }
    else { normal.append((k, v)) }
}

// 1. Title.
let icon = NSImageView(image: NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "approval")!)
icon.symbolConfiguration = .init(pointSize: 26, weight: .regular)
icon.contentTintColor = accent
let titleSpacer = NSView()
titleSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
let titleRow = fixed(NSStackView(views: [fixed(icon, w: 34, h: 34), text(req.title, .systemFont(ofSize: 13, weight: .semibold), .secondaryLabelColor),
                                         titleSpacer, badge(levelName, accent)]), w: inner)
titleRow.alignment = .centerY
titleRow.spacing = 10

var blocks: [NSView] = [titleRow]

// 2. The headline: the first primary row (who it goes to), large.
if let (_, v) = primary.first { blocks.append(text(v, .systemFont(ofSize: 20, weight: .bold))) }

// 3. The message: what he reads first, on white, framed in the attention colour.
let scroll = NSScrollView()
scroll.hasVerticalScroller = true
scroll.drawsBackground = false
scroll.borderType = .noBorder
let body = NSTextView()
body.isEditable = false
body.drawsBackground = false
body.font = .systemFont(ofSize: 16)
body.textColor = .black
body.string = req.body
body.textContainerInset = NSSize(width: 12, height: 12)
body.appearance = NSAppearance(named: .aqua)  // black on white even in dark mode
body.autoresizingMask = [.width]
body.isVerticallyResizable = true
scroll.documentView = body
let lines = max(2, min(12, req.body.split(separator: "\n", omittingEmptySubsequences: false).count + req.body.count / 64))
let frame = NSBox()
frame.boxType = .custom
frame.cornerRadius = 8
frame.borderWidth = 3
frame.borderColor = accent
frame.fillColor = .white  // the message is what he reads first: white in any theme
frame.contentViewMargins = NSSize(width: 2, height: 2)
frame.contentView = scroll
blocks.append(fixed(frame, w: inner, h: CGFloat(lines) * 22 + 30))

// 4. Context under it: the other primary rows, then the badges.
if primary.count > 1 {
    blocks.append(vstack(primary.dropFirst().map { k, v in text("\(k): \(v)", .systemFont(ofSize: 13), .secondaryLabelColor) }, 3))
}
if !badges.isEmpty {
    let colors: [NSColor] = [accent, .systemTeal, .systemGreen, .systemPink]
    let row = NSStackView(views: badges.enumerated().map { i, kv in badge("\(kv.0) \(kv.1)", colors[i % colors.count]) })
    row.spacing = 6
    blocks.append(row)
}

// 5. Details, smaller; 6. minor facts and who asked, smallest and grey.
if !normal.isEmpty { blocks.append(grid(normal, 12, .secondaryLabelColor)) }
let (chain, cwd) = requester()
let footer = minor + [("Запросил", chain.isEmpty ? "?" : chain), ("Папка", cwd)]
blocks.append(grid(footer, 10.5, .tertiaryLabelColor))

let note = fixed(NSTextField(), w: inner, h: 26)
note.placeholderString = req.commentHint
blocks.append(note)

// 7. Bottom row: Touch ID (listening from the start) on the left, buttons on the right.
let ctx = LAContext()
let sensor = LAAuthenticationView(context: ctx, controlSize: .small)
let touchNote = text("", .systemFont(ofSize: 12, weight: .medium), .secondaryLabelColor, wrap: false)
let spacer = NSView()
spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

final class Target: NSObject {
    var order: [NSButton] = []  // left to right as drawn: always?, no, now
    var selected = 0
    var listening = false

    @objc func no(_ b: NSButton?) { ctx.invalidate(); comment = note.stringValue.trimmed; finish(false, "refused", 1) }
    @objc func once(_ b: NSButton?) { pressYes("once") }
    @objc func always(_ b: NSButton?) { pressYes("always") }

    /// The scope a finger gives: that of the selected yes button, "once" otherwise.
    var fingerScope: String { order[selected].action == #selector(always(_:)) ? "always" : "once" }

    func select(_ i: Int) {
        selected = max(0, min(order.count - 1, i))
        for (n, b) in order.enumerated() { b.keyEquivalent = n == selected ? "\r" : "" }  // the blue one
        if listening { touchNote.stringValue = fingerScope == "always" ? "Палец = да, всегда" : "Палец = да, сейчас" }
    }

    func pressSelected() { order[selected].performClick(nil) }

    /// Touch ID from the start: a finger is a yes.
    func listen() {
        var err: NSError?
        guard req.auth, ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else {
            sensor.isHidden = true
            touchNote.stringValue = req.auth ? "Touch ID недоступен: после «Да» пароль Mac" : ""
            return
        }
        listening = true
        select(selected)
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: req.title) { ok, e in
            DispatchQueue.main.async {
                if ok {
                    scope = self.fingerScope
                    comment = note.stringValue.trimmed
                    finish(true, "touch-id", 0)
                }
                self.listening = false
                sensor.isHidden = true
                let code = (e as? LAError)?.code
                if code == .appCancel || code == .systemCancel { return }
                touchNote.stringValue = "Палец не распознан: «Да» спросит пароль Mac"
            }
        }
    }

    func pressYes(_ s: String) {
        scope = s
        comment = note.stringValue.trimmed
        if !req.auth { finish(true, "button", 0) }
        if listening {  // the sensor is already waiting: the button only sets the scope
            select(order.firstIndex { $0.action == (s == "always" ? #selector(always(_:)) : #selector(once(_:))) } ?? selected)
            touchNote.stringValue = s == "always" ? "Приложите палец: да, всегда" : "Приложите палец: да, сейчас"
            return
        }
        // Touch ID unavailable or failed: the system password sheet, never a silent yes.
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
// "Always" sits alone on the left, away from the two everyday answers, so a quick
// Return or a reflex click on the right never grants something for good.
let alwaysButton = req.always.map { button($0, #selector(Target.always(_:))) }
alwaysButton?.bezelStyle = .recessed
if let a = alwaysButton { target.order.append(a) }
target.order.append(button(req.cancel, #selector(Target.no(_:))))
target.order.append(button(req.action, #selector(Target.once(_:))))
let leftSide: [NSView] = alwaysButton.map { [$0] } ?? []
let buttons = fixed(NSStackView(views: leftSide + [fixed(sensor, w: 24, h: 24), touchNote, spacer] + target.order.filter { $0 !== alwaysButton }), w: inner)
buttons.spacing = 8
buttons.alignment = .centerY
blocks.append(buttons)
let keysHint = "←/→ выбрать · Enter нажать · Esc нет · палец = да"
let hints = text(keysHint, .systemFont(ofSize: 10.5), .tertiaryLabelColor, wrap: false)
blocks.append(hints)

let stack = vstack(blocks, 14)
stack.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 14, right: 20)
stack.setCustomSpacing(8, after: titleRow)
stack.setCustomSpacing(6, after: buttons)

// A coloured stripe on the left edge: the kind of action at a glance.
let stripe = NSView()
stripe.wantsLayer = true
stripe.layer?.backgroundColor = accent.cgColor
let content = NSView()
content.wantsLayer = true
content.layer?.backgroundColor = accent.withAlphaComponent(level == "red" ? 0.12 : 0.07).cgColor  // the window's tint
for v in [stack, stripe] { v.translatesAutoresizingMaskIntoConstraints = false; content.addSubview(v) }
NSLayoutConstraint.activate([
    stack.leadingAnchor.constraint(equalTo: content.leadingAnchor), stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
    stack.topAnchor.constraint(equalTo: content.topAnchor), stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    stripe.leadingAnchor.constraint(equalTo: content.leadingAnchor), stripe.topAnchor.constraint(equalTo: content.topAnchor),
    stripe.bottomAnchor.constraint(equalTo: content.bottomAnchor), stripe.widthAnchor.constraint(equalToConstant: level == "red" ? 6 : 4),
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

// Keys. While he types in the comment, arrows and Return belong to the text; Return there
// leaves the field, it never presses a button.
// The window takes the keyboard when it appears; for 1.5 s it ignores Return and arrows, so
// a sentence he was typing elsewhere does not press a button (measured: it did).
let shownAt = Date()
NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
    if Date().timeIntervalSince(shownAt) < 1.5 && e.keyCode != 53 { return nil }
    let editing = (panel.firstResponder as? NSTextView)?.isFieldEditor == true
    switch e.keyCode {
    case 53: target.no(nil); return nil                                   // Esc
    case 36, 76:                                                          // Return, Enter
        if editing { panel.makeFirstResponder(nil) } else { target.pressSelected() }
        return nil
    case 123 where !editing: target.select(target.selected - 1); return nil  // ←
    case 124 where !editing: target.select(target.selected + 1); return nil  // →
    default: return e
    }
}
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

// ---- the second answerer: he is away from the Mac --------------------------------------
//
// "remote": ["~/path/to/command", "arg"] in ~/.solo/approve.json is started while the window
// waits: at once when nobody touched the Mac for a minute, else after "remote_after" seconds
// (15). It gets the request as JSON on stdin and answers with one line {"approved": bool,
// "comment": ""}: exit 0 with true is a yes, exit 1 with false is a no, anything else means it
// could not ask, and the window goes on waiting. The first answer wins; SIGTERM tells it the
// answer came from here. Never asked for a red request, and never gives "always".
// The command must take the yes from something an agent on this Mac cannot write.
func askRemote() {
    guard let cmd = settings["remote"] as? [String], let tool = cmd.first else { return }
    let phone = Process(), input = Pipe(), output = Pipe()
    phone.executableURL = URL(fileURLWithPath: (tool as NSString).expandingTildeInPath)
    phone.arguments = Array(cmd.dropFirst())
    phone.standardInput = input
    phone.standardOutput = output
    phone.standardError = FileHandle.nullDevice
    phone.terminationHandler = { done in
        let said = output.fileHandleForReading.readDataToEndOfFile().split(separator: 10).last ?? Data()
        let answer = (try? JSONSerialization.jsonObject(with: said)) as? [String: Any] ?? [:]
        let code = done.terminationReason == .exit ? done.terminationStatus : -1
        DispatchQueue.main.async { remoteSaid(answer, code) }
    }
    let left = req.timeout - Date().timeIntervalSince(shownAt0) - 5
    let ask: [String: Any] = [
        "title": req.title, "body": req.body, "meta": req.meta.map { [$0.0, $0.1] }, "level": level, "kind": req.kind,
        "asked_by": [chain, cwd].filter { !$0.isEmpty }.joined(separator: " · "), "timeout": left
    ]
    guard left > 10, let data = try? JSONSerialization.data(withJSONObject: ask) else { return }
    guard (try? phone.run()) != nil else { return }
    remote = phone
    DispatchQueue.global().async {
        try? input.fileHandleForWriting.write(contentsOf: data)
        try? input.fileHandleForWriting.close()
    }
    hints.stringValue = "Спросил и в телефоне · " + keysHint
}
/// Only a clean answer counts: true with exit 0, false with exit 1.
func remoteSaid(_ answer: [String: Any], _ code: Int32) {
    guard remote != nil else { return }
    remote = nil
    guard let yes = answer["approved"] as? Bool, code == (yes ? 0 : 1) else {
        hints.stringValue = "Телефон не ответил, жду здесь · " + keysHint
        return
    }
    ctx.invalidate()
    scope = yes ? "once" : nil
    comment = answer["comment"] as? String ?? ""
    finish(yes, yes ? "remote" : "remote-no", yes ? 0 : 1)
}
if req.auth && level != "red" {
    signal(SIGPIPE, SIG_IGN)
    let anyInput = CGEventType(rawValue: ~0)!
    let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    let after = idle > 60 ? 0 : settings["remote_after"] as? Double ?? 15
    Timer.scheduledTimer(withTimeInterval: after, repeats: false) { _ in askRemote() }
}

panel.center()
app.activate(ignoringOtherApps: true)
panel.makeKeyAndOrderFront(nil)
panel.makeFirstResponder(nil)  // focus on the buttons, not the comment field
target.select(target.order.count - 1)  // "yes, now" is selected; Return presses it, a finger confirms
target.listen()
app.run()
