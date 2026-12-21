import AppKit
import Darwin

struct Reply: Decodable {
    struct State: Decodable {
        let dictation: Bool
        let dictation_mode: String
    }
    let ok: Bool
    let state: State
}

func label(_ data: Data) -> String? {
    guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
          reply.ok, reply.state.dictation else { return nil }
    return ["auto": "🎙 AUTO", "space": "🎙 SPACE"][reply.state.dictation_mode]
}

let path = ProcessInfo.processInfo.environment["HANDSFREE_STATUS_SOCKET"] ??
    NSHomeDirectory() + "/.local/state/herdr/plugins/ranolp.handsfree/control.sock"

func readMode() -> String? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    var timeout = timeval(tv_sec: 0, tv_usec: 300000)
    var yes: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout.size(ofValue: yes)))
    for option in [SO_RCVTIMEO, SO_SNDTIMEO] {
        setsockopt(fd, SOL_SOCKET, option, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout)))
    }
    var addr = sockaddr_un()
    let length = socklen_t(MemoryLayout.size(ofValue: addr))
    addr.sun_len = UInt8(length)
    addr.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8) + [0]
    guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
    withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
    let result = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, length) }
    }
    guard result == 0 else { return nil }
    let request = Data((#"{"cmd":"status"}"# + "\n").utf8)
    guard request.withUnsafeBytes({ write(fd, $0.baseAddress, $0.count) }) == request.count else { return nil }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 512)
    while data.count < 4096 {
        let count = read(fd, &buffer, buffer.count)
        guard count > 0 else { break }
        data.append(contentsOf: buffer.prefix(count))
        if data.last == 10 { break }
    }
    return label(data)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
var item: NSStatusItem?
func display(_ mode: String?) {
    guard let mode else {
        if let current = item { NSStatusBar.system.removeStatusItem(current) }
        item = nil
        return
    }
    if item == nil { item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength) }
    if item?.button?.title != mode { item?.button?.title = mode }
}

#if TEST
for (enabled, mode, expected) in [(true,"space","🎙 SPACE" as String?), (false,"space",nil),
                                  (true,"auto","🎙 AUTO"), (false,"auto",nil), (true,"other",nil)] {
    let data = try! JSONSerialization.data(withJSONObject: ["ok":true,"state":["dictation":enabled,"dictation_mode":mode]])
    display(label(data))
    precondition(item?.button?.title == expected && (item == nil) == (expected == nil))
}
precondition(label(Data()) == nil)
print("tests passed, current:", readMode() ?? "hidden")
#else
let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "handsfree.mode"))
timer.schedule(deadline: .now(), repeating: .seconds(1), leeway: .milliseconds(100))
timer.setEventHandler {
    let mode = readMode()
    DispatchQueue.main.async { display(mode) }
}
timer.resume()
app.run()
#endif
