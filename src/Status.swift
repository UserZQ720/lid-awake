import AppKit

final class StatusController: NSObject, NSApplicationDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let label = NSMenuItem(title: "正在读取状态…", action: nil, keyEquivalent: "")
        label.tag = 1
        menu.addItem(label)
        item.menu = menu
        updateStatus()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.updateStatus()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil
        )
    }

    @objc private func wake() { updateStatus() }

    private func updateStatus() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        var state: Bool?
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if process.terminationStatus == 0, let output = String(data: data, encoding: .utf8) {
                for line in output.split(whereSeparator: \.isNewline) {
                    let fields = line.split(whereSeparator: \.isWhitespace)
                    if fields.count >= 2 && fields[0] == "SleepDisabled" {
                        if fields[1] == "1" { state = true }
                        if fields[1] == "0" { state = false }
                        break
                    }
                }
            }
        } catch {}
        let title = state == true ? "合盖活跃已开启" : state == false ? "合盖活跃已关闭" : "合盖活跃状态未知"
        item.button?.image = makeIcon(state)
        item.button?.toolTip = title
        item.button?.setAccessibilityLabel(title)
        item.menu?.item(withTag: 1)?.title = title
    }

    private func makeIcon(_ state: Bool?) -> NSImage {
        let dark = item.button?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let image = NSImage(size: NSSize(width: 25, height: 18), flipped: false) { _ in
            (dark ? NSColor.white : NSColor.black).setStroke()
            let screen = NSBezierPath(roundedRect: NSRect(x: 2, y: 5, width: 15, height: 10), xRadius: 1.5, yRadius: 1.5)
            screen.lineWidth = 1.4
            screen.stroke()
            let base = NSBezierPath()
            base.move(to: NSPoint(x: 1, y: 3.5))
            base.line(to: NSPoint(x: 19, y: 3.5))
            base.lineWidth = 1.5
            base.lineCapStyle = .round
            base.stroke()
            let dot = NSBezierPath(ovalIn: NSRect(x: 16, y: 9, width: 8, height: 8))
            (state == true ? NSColor.systemGreen : state == false ? NSColor.systemRed : NSColor.systemGray).setFill()
            dot.fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}

let application = NSApplication.shared
let controller = StatusController()
application.delegate = controller
application.setActivationPolicy(.accessory)
application.run()
