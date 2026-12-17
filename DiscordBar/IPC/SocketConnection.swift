import Foundation
import Darwin

enum SocketError: Error, LocalizedError {
    case noSocketFound
    case pathTooLong
    case system(String, Int32)
    case closed

    var errorDescription: String? {
        switch self {
        case .noSocketFound: "Discord IPC socket not found (is Discord running?)"
        case .pathTooLong: "Socket path too long"
        case .system(let op, let code): "\(op) failed: \(String(cString: strerror(code)))"
        case .closed: "Connection closed"
        }
    }
}

/// Unix domain socket to Discord. Event driven (DispatchSource), no polling.
final class SocketConnection: @unchecked Sendable {
    let frames: AsyncThrowingStream<Frame, Error>
    private let continuation: AsyncThrowingStream<Frame, Error>.Continuation
    private let fd: Int32
    private let queue = DispatchQueue(label: "DiscordBar.ipc")
    private var source: DispatchSourceRead?
    private var decoder = FrameDecoder()
    private var isClosed = false

    private init(fd: Int32) {
        self.fd = fd
        let (stream, cont) = AsyncThrowingStream.makeStream(of: Frame.self)
        frames = stream
        continuation = cont
    }

    /// Same lookup order as Discord: XDG_RUNTIME_DIR, TMPDIR, TMP, TEMP, /tmp.
    static func candidatePaths() -> [String] {
        let env = ProcessInfo.processInfo.environment
        var dirs: [String] = ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"].compactMap { env[$0] }
        dirs.append("/tmp")
        var seen = Set<String>()
        var paths: [String] = []
        for dir in dirs {
            var d = dir
            while d.count > 1, d.hasSuffix("/") { d.removeLast() }
            guard seen.insert(d).inserted else { continue }
            for n in 0...9 { paths.append("\(d)/discord-ipc-\(n)") }
        }
        return paths
    }

    static func connectToDiscord() throws -> SocketConnection {
        for path in candidatePaths() {
            if let conn = try? connect(path: path) { return conn }
        }
        throw SocketError.noSocketFound
    }

    static func connect(path: String) throws -> SocketConnection {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SocketError.system("socket", errno) }
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8) + [0]
        guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
            Darwin.close(fd)
            throw SocketError.pathTooLong
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, len) }
        }
        guard rc == 0 else {
            let code = errno
            Darwin.close(fd)
            throw SocketError.system("connect", code)
        }
        let conn = SocketConnection(fd: fd)
        conn.startReading()
        return conn
    }

    private func startReading() {
        let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        src.setEventHandler { [weak self] in self?.readAvailable() }
        let fd = self.fd
        src.setCancelHandler { Darwin.close(fd) }
        source = src
        src.resume()
    }

    private func readAvailable() {
        var buf = [UInt8](repeating: 0, count: 64 * 1024)
        let n = read(fd, &buf, buf.count)
        if n > 0 {
            do {
                for frame in try decoder.append(buf[0..<n]) { continuation.yield(frame) }
            } catch {
                finish(error)
            }
        } else if n == 0 {
            finish(nil)
        } else if errno != EINTR && errno != EAGAIN {
            finish(SocketError.system("read", errno))
        }
    }

    private func finish(_ error: Error?) {
        guard !isClosed else { return }
        isClosed = true
        source?.cancel()
        source = nil
        continuation.finish(throwing: error)
    }

    func send(opcode: UInt32, payload: Data) throws {
        let data = FrameCodec.encode(opcode: opcode, payload: payload)
        try queue.sync {
            guard !isClosed else { throw SocketError.closed }
            var offset = 0
            while offset < data.count {
                let written = data[offset...].withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
                if written < 0 {
                    if errno == EINTR { continue }
                    throw SocketError.system("write", errno)
                }
                offset += written
            }
        }
    }

    func close() {
        queue.async { [weak self] in self?.finish(nil) }
    }
}
