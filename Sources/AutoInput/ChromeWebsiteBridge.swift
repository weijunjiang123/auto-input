import CoreFoundation
import Darwin
import Foundation
import AutoInputCore

struct ChromeWebsiteEvent: Codable {
    let domain: String?
    let sampledAt: Double
}

@MainActor
final class ChromeWebsiteBridge {
    static let extensionOrigin = "chrome-extension://imlnflfnajpnobmidaojdnlpkbclhbio/"
    private static let hostName = "com.local.autoinput.chrome"

    private var port: CFMessagePort?
    private var source: CFRunLoopSource?
    private let onEvent: (ChromeWebsiteEvent) -> Void

    init(onEvent: @escaping (ChromeWebsiteEvent) -> Void) {
        self.onEvent = onEvent
    }

    func start() -> Bool {
        if port != nil { return true }
        var context = CFMessagePortContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        guard let port = CFMessagePortCreateLocal(
            nil, Self.portName, { _, _, data, info in
                guard let data, let info else { return nil }
                let payload = data as Data
                let contextAddress = UInt(bitPattern: info)
                let received = MainActor.assumeIsolated {
                    guard let context = UnsafeRawPointer(bitPattern: contextAddress) else { return false }
                    let bridge = Unmanaged<ChromeWebsiteBridge>.fromOpaque(context).takeUnretainedValue()
                    guard let event = ChromeWebsiteBridge.decode(payload) else { return false }
                    bridge.onEvent(event)
                    return true
                }
                return received ? Unmanaged.passRetained(Data([1]) as CFData) : nil
            }, &context, nil
        ), let source = CFMessagePortCreateRunLoopSource(nil, port, 0) else { return false }
        self.port = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMessagePortInvalidate(port) }
        source = nil
        port = nil
    }

    static func installHost() throws -> URL {
        guard let resources = Bundle.main.resourceURL else { throw CocoaError(.fileNoSuchFile) }
        let host = resources.appendingPathComponent("chrome-host")
        let extensionFolder = resources.appendingPathComponent("Chrome", isDirectory: true)
        guard FileManager.default.isExecutableFile(atPath: host.path),
              FileManager.default.fileExists(atPath: extensionFolder.appendingPathComponent("manifest.json").path)
        else { throw CocoaError(.fileNoSuchFile) }
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Google/Chrome/NativeMessagingHosts", isDirectory: true)
        let manifest: [String: Any] = [
            "name": hostName,
            "description": "AutoInput website rules",
            "path": host.path,
            "type": "stdio",
            "allowed_origins": [extensionOrigin]
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent(hostName + ".json"), options: .atomic)
        return extensionFolder
    }

    static func runNativeHost(origin: String?) -> Bool {
        guard origin == extensionOrigin,
              let header = readExactly(4) else { return false }
        let size = header.enumerated().reduce(0) { $0 | (Int($1.element) << ($1.offset * 8)) }
        guard (1...1024).contains(size), let data = readExactly(size), decode(data) != nil else { return false }
        let delivered: Bool
        if let remote = CFMessagePortCreateRemote(nil, portName) {
            var reply: Unmanaged<CFData>?
            let replyMode = RunLoop.Mode.default.rawValue as CFString
            let status = CFMessagePortSendRequest(remote, 1, data as CFData, 0.1, 0.3, replyMode, &reply)
            let acknowledged = reply?.takeRetainedValue()
            delivered = status == kCFMessagePortSuccess && acknowledged != nil
        } else {
            delivered = false
        }
        let response = Data((delivered ? "{\"ok\":true}" : "{\"ok\":false}").utf8)
        FileHandle.standardOutput.write(Data([UInt8(response.count), 0, 0, 0]) + response)
        return true
    }

    private static var portName: CFString { "com.local.AutoInput.Chrome.\(getuid())" as CFString }

    private static func readExactly(_ size: Int) -> Data? {
        var data = Data()
        while data.count < size {
            guard let next = try? FileHandle.standardInput.read(upToCount: size - data.count), !next.isEmpty else {
                return nil
            }
            data.append(next)
        }
        return data
    }

    private static func decode(_ data: Data) -> ChromeWebsiteEvent? {
        guard data.count <= 1024,
              let event = try? JSONDecoder().decode(ChromeWebsiteEvent.self, from: data),
              event.sampledAt.isFinite else { return nil }
        if let domain = event.domain, WebsiteInputRule.normalizedDomain(domain) == nil {
            // Unsupported hosts use the same fallback as non-web Chrome pages.
            return ChromeWebsiteEvent(domain: nil, sampledAt: event.sampledAt)
        }
        return event
    }
}
