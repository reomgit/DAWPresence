import AppKit
import Foundation
import Darwin

final class DiscordConnection {
    private var fd: Int32 = -1
    private let clientID = "1053779878916395048"

    func closeConnection() {
        if fd >= 0 { Darwin.close(fd) }
        fd = -1
    }

    private func writeAll(_ data: Data) -> Bool {
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return true }
            var offset = 0
            while offset < bytes.count {
                let count = Darwin.write(fd, base.advanced(by: offset), bytes.count - offset)
                if count <= 0 { return false }
                offset += count
            }
            return true
        }
    }

    private func readAll(_ size: Int) -> Data? {
        var data = Data(count: size)
        let ok = data.withUnsafeMutableBytes { bytes in
            guard let base = bytes.baseAddress else { return true }
            var offset = 0
            while offset < size {
                let count = Darwin.read(fd, base.advanced(by: offset), size - offset)
                if count <= 0 { return false }
                offset += count
            }
            return true
        }
        return ok ? data : nil
    }

    private func send(_ opcode: UInt32, _ payload: [String: Any]) -> Bool {
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return false }
        var op = opcode.littleEndian
        var length = UInt32(body.count).littleEndian
        var frame = Data(bytes: &op, count: 4)
        frame.append(Data(bytes: &length, count: 4))
        frame.append(body)
        return writeAll(frame)
    }

    private func receive() -> [String: Any]? {
        guard let header = readAll(8) else { return nil }
        let length = header[4..<8].enumerated().reduce(0) { $0 | (Int($1.element) << (8 * $1.offset)) }
        guard length <= 1_000_000, let data = readAll(length),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json
    }

    private func connect() -> Bool {
        for index in 0...9 {
            let path = NSTemporaryDirectory() + "discord-ipc-\(index)"
            let socketFD = socket(AF_UNIX, SOCK_STREAM, 0)
            if socketFD < 0 { continue }
            var timeout = timeval(tv_sec: 1, tv_usec: 0)
            setsockopt(socketFD, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(socketFD, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            var address = sockaddr_un()
            address.sun_family = sa_family_t(AF_UNIX)
            let pathBytes = Array(path.utf8CString)
            guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
                Darwin.close(socketFD)
                continue
            }
            withUnsafeMutableBytes(of: &address.sun_path) { dest in
                for (i, byte) in pathBytes.enumerated() { dest[i] = UInt8(bitPattern: byte) }
            }
            let result = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(socketFD, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            guard result == 0 else { Darwin.close(socketFD); continue }
            fd = socketFD
            if send(0, ["v": 1, "client_id": clientID]),
               let response = receive(), response["evt"] as? String == "READY" { return true }
            closeConnection()
        }
        return false
    }

    func update(start: Date?, showTimer: Bool, details: String, state: String) -> Bool {
        if fd < 0 && !connect() { return false }
        var activity: Any = NSNull()
        if let start {
            var value: [String: Any] = [
                "details": details,
                "assets": ["large_image": "fl", "large_text": "FL Studio"]
            ]
            if !state.isEmpty { value["state"] = state }
            if showTimer { value["timestamps"] = ["start": Int(start.timeIntervalSince1970)] }
            activity = value
        }
        let nonce = UUID().uuidString
        guard send(1, ["cmd": "SET_ACTIVITY", "args": ["pid": ProcessInfo.processInfo.processIdentifier, "activity": activity], "nonce": nonce]) else {
            closeConnection()
            return false
        }
        // Discord can deliver events between command responses.
        for _ in 0..<5 {
            guard let response = receive() else { closeConnection(); return false }
            if response["nonce"] as? String == nonce {
                if response["evt"] as? String == "ERROR" { closeConnection(); return false }
                return true
            }
        }
        closeConnection()
        return false
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let discord = DiscordConnection()
    var currentPID: pid_t?
    var sessionStart: Date?
    var paused = UserDefaults.standard.bool(forKey: "paused")
    var showTimer = UserDefaults.standard.object(forKey: "showTimer") as? Bool ?? true
    var connected = false
    var lastActivity = ""
    var timer: Timer?
    var lastUpdate = Date.distantPast
    var details = UserDefaults.standard.string(forKey: "details") ?? "Making music"
    var activityState = UserDefaults.standard.string(forKey: "activityState") ?? ""
    var settingsWindow: NSWindow?
    let detailsField = NSTextField()
    let stateField = NSTextField()
    let sharingCheckbox = NSButton(checkboxWithTitle: "Share activity", target: nil, action: nil)
    let timerCheckbox = NSButton(checkboxWithTitle: "Show elapsed time", target: nil, action: nil)
    let statusLabel = NSTextField(labelWithString: "")
    let errorLabel = NSTextField(labelWithString: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGPIPE, SIG_IGN)
        status.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "DAWPresence")
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    func refresh() {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.image-line.flstudio").first
        if running?.processIdentifier != currentPID {
            currentPID = running?.processIdentifier
            sessionStart = running.map { $0.launchDate ?? Date() }
            lastActivity = ""
        }
        let start = paused ? nil : sessionStart
        let key = "\(start?.timeIntervalSince1970 ?? 0)-\(showTimer)"
        if key != lastActivity || !connected || Date().timeIntervalSince(lastUpdate) >= 15 {
            connected = discord.update(start: start, showTimer: showTimer, details: details, state: activityState)
            lastActivity = connected ? key : ""
            lastUpdate = Date()
        }
        rebuildMenu()
        sharingCheckbox.state = paused ? .off : .on
        timerCheckbox.state = showTimer ? .on : .off
        statusLabel.stringValue = displayState
    }

    var displayState: String {
        paused ? "Sharing paused" : (sessionStart == nil ? "Waiting for FL Studio" : (connected ? "Sharing FL Studio" : "Waiting for Discord"))
    }

    @objc func openSettings() {
        if settingsWindow == nil { createSettingsWindow() }
        detailsField.stringValue = details
        stateField.stringValue = activityState
        errorLabel.stringValue = ""
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func createSettingsWindow() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "DAWPresence Settings"
        window.isReleasedWhenClosed = false
        window.center()
        func label(_ text: String, y: CGFloat) -> NSTextField {
            let view = NSTextField(labelWithString: text)
            view.frame = NSRect(x: 24, y: y, width: 372, height: 20)
            return view
        }
        let heading = label("Discord activity", y: 278)
        heading.font = .boldSystemFont(ofSize: 17)
        statusLabel.frame = NSRect(x: 24, y: 251, width: 370, height: 20)
        sharingCheckbox.frame = NSRect(x: 24, y: 218, width: 350, height: 22)
        sharingCheckbox.target = self
        sharingCheckbox.action = #selector(togglePause)
        timerCheckbox.frame = NSRect(x: 24, y: 190, width: 350, height: 22)
        timerCheckbox.target = self
        timerCheckbox.action = #selector(toggleTimer)
        detailsField.frame = NSRect(x: 24, y: 133, width: 372, height: 24)
        stateField.frame = NSRect(x: 24, y: 76, width: 372, height: 24)
        stateField.placeholderString = "Optional"
        errorLabel.frame = NSRect(x: 24, y: 49, width: 372, height: 20)
        errorLabel.textColor = .systemRed
        errorLabel.font = .systemFont(ofSize: 11)
        let save = NSButton(title: "Save Messages", target: self, action: #selector(saveMessages))
        save.frame = NSRect(x: 258, y: 12, width: 138, height: 30)
        for view in [heading, statusLabel, sharingCheckbox, timerCheckbox, label("Message", y: 159),
                     detailsField, label("Second line", y: 102), stateField, errorLabel, save] {
            window.contentView?.addSubview(view)
        }
        settingsWindow = window
    }

    @objc func saveMessages() {
        let newDetails = detailsField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let newState = stateField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        func valid(_ text: String) -> Bool {
            (2...128).contains(text.utf16.count) && !text.contains(where: { $0.isNewline })
        }
        guard valid(newDetails), newState.isEmpty || valid(newState) else {
            errorLabel.stringValue = "Each message must contain 2–128 characters."
            return
        }
        details = newDetails
        activityState = newState
        UserDefaults.standard.set(details, forKey: "details")
        UserDefaults.standard.set(activityState, forKey: "activityState")
        detailsField.stringValue = details
        stateField.stringValue = activityState
        errorLabel.stringValue = ""
        lastActivity = ""
        refresh()
    }

    func rebuildMenu() {
        let menu = NSMenu()
        let info = NSMenuItem(title: displayState, action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let pauseItem = NSMenuItem(title: paused ? "Resume Sharing" : "Pause Sharing", action: #selector(togglePause), keyEquivalent: "")
        pauseItem.target = self
        menu.addItem(pauseItem)
        let timerItem = NSMenuItem(title: "Show Elapsed Time", action: #selector(toggleTimer), keyEquivalent: "")
        timerItem.target = self
        timerItem.state = showTimer ? .on : .off
        menu.addItem(timerItem)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit DAWPresence", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        status.menu = menu
    }

    @objc func togglePause() {
        paused.toggle()
        UserDefaults.standard.set(paused, forKey: "paused")
        lastActivity = ""
        refresh()
    }

    @objc func toggleTimer() {
        showTimer.toggle()
        UserDefaults.standard.set(showTimer, forKey: "showTimer")
        lastActivity = ""
        refresh()
    }

    @objc func quitApp() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        _ = discord.update(start: nil, showTimer: false, details: details, state: activityState)
        discord.closeConnection()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
