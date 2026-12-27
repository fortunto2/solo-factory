// A small private window for `secret show`: one row per secret, masked, with Copy and Show buttons.
// Reads [{"label","value","plain"}] as JSON from stdin, so no value is ever in argv, a file or the terminal.
// A copied value is marked concealed (clipboard managers skip it), stays on this Mac (no Universal
// Clipboard) and is cleared after 60 s unless something else was copied meanwhile.
// sharingType = .none hides the window from older capture APIs only: a current screen recorder still
// sees it, which is why values stay masked until Show is pressed.
import AppKit

struct Row: Decodable { let label: String; let value: String; let plain: Bool }

let clearAfter = 60.0
let closeAfter = 300.0

@MainActor final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let rows: [Row]
    var fields: [NSTextField] = []
    var window: NSWindow!
    let status = NSTextField(labelWithString: "Values are masked. Copy works without showing them.")
    var pendingClear = false

    init(rows: [Row]) { self.rows = rows }

    static func mask(_ v: String) -> String {
        let digits = v.filter { !$0.isWhitespace }
        let isCard = digits.count >= 13 && digits.allSatisfy(\.isNumber)
        return isCard ? "•••• •••• •••• " + digits.suffix(4) : String(repeating: "•", count: 6)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let grid = NSGridView(views: rows.enumerated().map { i, r in
            let f = NSTextField(labelWithString: r.plain ? r.value : Self.mask(r.value))
            f.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
            fields.append(f)
            let copy = NSButton(title: "Copy", target: self, action: #selector(copyRow(_:)))
            let show = NSButton(title: "Show", target: self, action: #selector(toggleRow(_:)))
            copy.tag = i
            show.tag = i
            if i < 9 { copy.keyEquivalent = "\(i + 1)"; copy.keyEquivalentModifierMask = .command }
            return [NSTextField(labelWithString: r.label), f, copy, r.plain ? NSGridCell.emptyContentView : show]
        })
        grid.rowSpacing = 10
        grid.columnSpacing = 14
        grid.rowAlignment = .firstBaseline
        grid.column(at: 1).width = 230
        status.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [grid, status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        let pad: CGFloat = 18
        let content = NSView()
        content.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: pad),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -pad),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: pad),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -pad),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: stack.trailingAnchor),
        ])
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Secrets"
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.sharingType = .none
        window.level = .floating
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + closeAfter) { self.window.close() }
    }

    @objc func copyRow(_ b: NSButton) {
        let board = NSPasteboard.general
        board.prepareForNewContents(with: .currentHostOnly)
        let item = NSPasteboardItem()
        item.setString(rows[b.tag].value, forType: .string)
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        board.writeObjects([item])
        let mine = board.changeCount
        pendingClear = true
        status.stringValue = "\(rows[b.tag].label) copied, cleared in \(Int(clearAfter)) s."
        DispatchQueue.main.asyncAfter(deadline: .now() + clearAfter) {
            guard board.changeCount == mine else { return }
            board.clearContents()
            self.pendingClear = false
            self.status.stringValue = "Clipboard cleared."
            if !self.window.isVisible { NSApp.terminate(nil) }
        }
    }

    @objc func toggleRow(_ b: NSButton) {
        let hidden = b.title == "Show"
        fields[b.tag].stringValue = hidden ? rows[b.tag].value : Self.mask(rows[b.tag].value)
        b.title = hidden ? "Hide" : "Show"
    }

    // Closing the window must not leave a copied value behind: stay alive until it is cleared.
    func windowWillClose(_ n: Notification) {
        guard pendingClear else { return NSApp.terminate(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + clearAfter + 1) { NSApp.terminate(nil) }
    }
}

guard let rows = try? JSONDecoder().decode([Row].self, from: FileHandle.standardInput.readDataToEndOfFile()),
      !rows.isEmpty else {
    FileHandle.standardError.write(Data("show: expected rows as JSON on stdin\n".utf8))
    exit(2)
}
if CommandLine.arguments.contains("--check") { print("\(rows.count) rows"); exit(0) }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller(rows: rows)
app.delegate = controller
app.run()
