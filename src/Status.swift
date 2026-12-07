import AppKit

enum LidState: Equatable {
    case enabled, systemDefault, unknown

    static func read(_ text: String, exitCode: Int32) -> LidState {
        guard exitCode == 0 else { return .unknown }
        for row in text.split(whereSeparator: \.isNewline) {
            let cols = row.split(whereSeparator: \.isWhitespace)
            if cols.first == "SleepDisabled" {
                guard cols.count == 2 else { return .unknown }
                switch cols[1] {
                case "1": return .enabled
                case "0": return .systemDefault
                default: return .unknown
                }
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .unknown : .systemDefault
    }

    var showsGreenDot: Bool { self == .enabled }

    var subtitle: String {
        switch self {
        case .enabled: return "已开启 · 合盖时保持唤醒"
        case .systemDefault: return "已关闭 · 由 macOS 管理休眠"
        case .unknown: return "暂时无法读取休眠状态"
        }
    }

    var switchBundle: String? {
        switch self {
        case .enabled: return "关闭合盖活跃.app"
        case .systemDefault: return "合盖活跃.app"
        case .unknown: return nil
        }
    }
}


enum PowerSource: Equatable {
    case pluggedIn, battery(Int), unknown

    static func parse(_ text: String, exitCode: Int32) -> PowerSource {
        guard exitCode == 0 else { return .unknown }
        let lines = text.split(whereSeparator: \.isNewline)
        guard let line = lines.first?.trimmingCharacters(in: .whitespaces) else { return .unknown }
        if line == "Now drawing from 'AC Power'" { return .pluggedIn }
        guard line == "Now drawing from 'Battery Power'",
              let row = lines.dropFirst().first(where: { $0.contains("InternalBattery") }),
              let match = row.range(of: #"(?<!\d)\d{1,3}%"#, options: .regularExpression),
              let level = Int(row[match].dropLast()), (0...100).contains(level) else { return .unknown }
        return .battery(level)
    }

    static func readCurrent() -> PowerSource {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "batt"]
        process.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C"]) { _, value in value }
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let text = String(data: data, encoding: .utf8) else { return .unknown }
            return parse(text, exitCode: process.terminationStatus)
        } catch { return .unknown }
    }

    var belowLimit: Bool {
        if case let .battery(percent) = self { return percent < 30 }
        return false
    }

    func shouldTurnOff(_ state: LidState) -> Bool { belowLimit && state == .enabled }

    var summary: String {
        switch self {
        case .pluggedIn: return "已接电 · 不限制时长"
        case let .battery(percent):
            return "电池 \(percent)% · 低于 30% 自动关闭"
        case .unknown: return "无法读取电量 · 自动保护暂不可用"
        }
    }
}

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--self-test" {
    let path = CommandLine.arguments[2]
    let tests: [(String, PowerSource, Bool)] = [
        ("Now drawing from 'AC Power'\n -InternalBattery-0 (id=1) 14%; charging", .pluggedIn, false),
        ("Now drawing from 'AC Power'\n -InternalBattery-0 (id=1) 100%; charged", .pluggedIn, false),
        ("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1) 31%; discharging", .battery(31), false),
        ("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1) 30%; discharging", .battery(30), false),
        ("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1) 29%; discharging", .battery(29), true),
        ("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1) 0%; discharging", .battery(0), true),
        ("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1) 101%", .unknown, false),
        ("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1) missing", .unknown, false)
    ]
    for (sample, expected, shouldOff) in tests {
        let power = PowerSource.parse(sample, exitCode: 0)
        precondition(power == expected)
        precondition(power.shouldTurnOff(.enabled) == shouldOff)
        precondition(!power.shouldTurnOff(.systemDefault) && !power.shouldTurnOff(.unknown))
    }
    precondition(PowerSource.parse(tests[4].0, exitCode: 1) == .unknown)
    print("PASS: AC and charged, 31/30/29/0 percent, invalid data, never re-enables")
    precondition(LidState.read("SleepDisabled 1", exitCode: 0).switchBundle == "关闭合盖活跃.app")
    precondition(LidState.read("SleepDisabled 0", exitCode: 0).switchBundle == "合盖活跃.app")
    precondition(LidState.read("System-wide power settings:", exitCode: 0) == .systemDefault)
    precondition(LidState.read("SleepDisabled 7", exitCode: 0) == .unknown)
    precondition(LidState.read("", exitCode: 1).switchBundle == nil)
    for id in ["合盖活跃.app", "关闭合盖活跃.app"] {
        let suffix = "/Contents/Resources/target"
        let target = try String(contentsOfFile: path + "/" + id + suffix, encoding: .utf8)
        precondition(target.trimmingCharacters(in: .whitespacesAndNewlines) == (id.hasPrefix("关闭") ? "0" : "1"))
    }
    precondition(LidState.read("SleepDisabled 1", exitCode: 0).showsGreenDot)
    precondition(!LidState.read("SleepDisabled 0", exitCode: 0).showsGreenDot)
    precondition(!LidState.read("", exitCode: 1).showsGreenDot)
    print("PASS: direction, original switch targets, green dot only when enabled")
    exit(0)
}

final class GreenStatusDot: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemGreen.setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 0.35, dy: 0.35)).fill()
    }
}

final class StatusController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let dot = GreenStatusDot()
    private let status = NSMenuItem(title: "正在读取状态…", action: nil, keyEquivalent: "")
    private let powerStatus = NSMenuItem(title: "正在读取电量…", action: nil, keyEquivalent: "")
    private let toggle = NSMenuItem(title: "合盖时保持唤醒", action: #selector(toggleAwake), keyEquivalent: "")
    private var timer: Timer?
    private var launching = false
    private var autoClosing = false
    private var autoFailed = false
    private var nextAutoAttempt: TimeInterval = 0
    private let switches = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Lid Awake/Switches", isDirectory: true)

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.delegate = self
        menu.autoenablesItems = false
        let name = NSMenuItem(title: "合盖活跃", action: nil, keyEquivalent: "")
        name.isEnabled = false
        status.isEnabled = false
        toggle.target = self
        menu.addItem(name)
        menu.addItem(status)
        powerStatus.isEnabled = false
        menu.addItem(powerStatus)
        menu.addItem(.separator())
        menu.addItem(toggle)
        item.menu = menu

        if let image = NSImage(systemSymbolName: "laptopcomputer", accessibilityDescription: "合盖活跃") {
            image.isTemplate = true
            item.button?.image = image
        } else {
            item.button?.title = "合盖"
        }

        if let button = item.button {
            dot.isHidden = true
            dot.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(dot)
            NSLayoutConstraint.activate([
                dot.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -3),
                dot.topAnchor.constraint(equalTo: button.topAnchor, constant: 4),
                dot.widthAnchor.constraint(equalToConstant: 6),
                dot.heightAnchor.constraint(equalToConstant: 6)
            ])
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(afterWake), name: NSWorkspace.didWakeNotification, object: nil)
    }
    func menuWillOpen(_ menu: NSMenu) { refresh() }
    @objc private func afterWake() { refresh() }

    private func snapshot() -> LidState {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let text = String(data: bytes, encoding: .utf8) else { return .unknown }
            return LidState.read(text, exitCode: process.terminationStatus)
        } catch { return .unknown }
    }

    private func refresh() {
        let state = snapshot(), power = PowerSource.readCurrent()
        if !power.belowLimit || state != .enabled {
            nextAutoAttempt = 0
            autoFailed = false
        }
        if power.shouldTurnOff(state), !launching, !autoClosing,
           ProcessInfo.processInfo.systemUptime >= nextAutoAttempt {
            autoTurnOff()
        }
        powerStatus.title = autoFailed ? "自动关闭失败 · 请手动关闭并检查权限" : power.summary
        dot.isHidden = !state.showsGreenDot
        status.title = state.subtitle
        toggle.state = state == .enabled ? .on : .off
        toggle.isEnabled = !launching && !autoClosing && state.switchBundle != nil
            && (state == .enabled || !power.belowLimit)
        item.button?.toolTip = "合盖活跃：" + state.subtitle
        item.button?.setAccessibilityLabel("合盖活跃，" + state.subtitle)
    }

    private func autoTurnOff() {
        guard PowerSource.readCurrent().shouldTurnOff(snapshot()) else { return }
        // Only this literal OFF command is permitted in the background.
        // Never prompt for credentials or install a permission rule here.
        autoClosing = true
        nextAutoAttempt = ProcessInfo.processInfo.systemUptime + 60
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-k", "-n", "--", "/usr/bin/pmset", "-a", "disablesleep", "0"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] job in
            let succeeded = job.terminationReason == .exit && job.terminationStatus == 0
            DispatchQueue.main.async {
                self?.autoFailed = !succeeded || self?.snapshot() == .enabled
                self?.autoClosing = false
                self?.refresh()
            }
        }
        do { try process.run() } catch {
            autoClosing = false
            autoFailed = true
        }
    }

    @objc private func toggleAwake() {
        let state = snapshot()
        guard !launching, !autoClosing, let name = state.switchBundle,
              state == .enabled || !PowerSource.readCurrent().belowLimit else { refresh(); return }
        let target = switches.appendingPathComponent(name, isDirectory: true)
        guard FileManager.default.fileExists(atPath: target.path) else { alert("没有找到原版开关。"); return }
        launching = true
        refresh()
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: target, configuration: config) { [weak self] _, error in
            DispatchQueue.main.async {
                if let error { self?.alert(error.localizedDescription) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    self?.launching = false
                    self?.refresh()
                }
            }
        }
    }

    private func alert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "无法打开合盖开关"
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

let app = NSApplication.shared
let controller = StatusController()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
