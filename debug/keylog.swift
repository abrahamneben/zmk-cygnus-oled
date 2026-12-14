// Raw keyboard event logger for macOS. See README.md in this directory.
// Build: swiftc -O keylog.swift -o keylog
// Run:   ./keylog [logfile]
// Needs Input Monitoring permission for your terminal app
// (System Settings > Privacy & Security > Input Monitoring).
// Ctrl-C to quit.

import AppKit
import CoreGraphics
import Foundation

let modNames: [Int64: String] = [
    55: "L-CMD", 54: "R-CMD", 59: "L-CTRL", 62: "R-CTRL",
    56: "L-SHIFT", 60: "R-SHIFT", 58: "L-OPT", 61: "R-OPT", 57: "CAPS", 63: "FN",
]
let specialNames: [Int64: String] = [
    36: "ENTER", 48: "TAB", 49: "SPACE", 51: "BKSP", 53: "ESC",
    123: "LEFT", 124: "RIGHT", 125: "DOWN", 126: "UP", 115: "HOME", 119: "END",
]

let logPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : nil
var logHandle: FileHandle? = nil
if let p = logPath {
    FileManager.default.createFile(atPath: p, contents: nil)
    logHandle = FileHandle(forWritingAtPath: p)
}

let clock: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f }()
var last: UInt64 = 0
var held: [Int64: UInt64] = [:]  // keycode -> down timestamp

func flagStr(_ f: CGEventFlags) -> String {
    var s = ""
    if f.contains(.maskControl) { s += "⌃" }
    if f.contains(.maskAlternate) { s += "⌥" }
    if f.contains(.maskShift) { s += "⇧" }
    if f.contains(.maskCommand) { s += "⌘" }
    return s
}

func keyName(_ code: Int64, _ event: CGEvent) -> String {
    if let m = modNames[code] { return m }
    if let s = specialNames[code] { return s }
    if let ns = NSEvent(cgEvent: event), let c = ns.charactersIgnoringModifiers, !c.isEmpty {
        return c
    }
    return "kc\(code)"
}

func out(_ line: String) {
    print(line)
    fflush(stdout)
    logHandle?.write((line + "\n").data(using: .utf8)!)
}

let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
    | (1 << CGEventType.flagsChanged.rawValue)

let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { return Unmanaged.passUnretained(event) }
    let now = event.timestamp / 1_000_000  // ns -> ms
    let dt = last == 0 ? 0 : Int(now - last)
    last = now
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags
    let name = keyName(code, event)
    var action: String
    var note = ""

    switch type {
    case .keyDown:
        action = "DOWN"
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { action = "RPT " }
        held[code] = now
        if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
            note = "   <<< SHORTCUT \(flagStr(flags))\(name.uppercased())"
        }
    case .keyUp:
        action = "UP  "
        if let d = held.removeValue(forKey: code) { note = "   (held \(now - d)ms)" }
    case .flagsChanged:
        let isDown = held[code] == nil
        action = isDown ? "MOD+" : "MOD-"
        if isDown { held[code] = now } else if let d = held.removeValue(forKey: code) { note = "   (held \(now - d)ms)" }
    default:
        return Unmanaged.passUnretained(event)
    }
    out(String(format: "%@ +%5dms  %@  %-8@ [%@]%@", clock.string(from: Date()), dt, action, name, flagStr(flags), note))
    return Unmanaged.passUnretained(event)
}

guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                  options: .listenOnly, eventsOfInterest: CGEventMask(mask),
                                  callback: callback, userInfo: nil) else {
    print("Could not create event tap. Grant Input Monitoring to your terminal app, then restart it.")
    exit(1)
}
let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
print("Logging keys\(logPath.map { " to \($0)" } ?? "")... Ctrl-C to stop.")
CFRunLoopRun()
