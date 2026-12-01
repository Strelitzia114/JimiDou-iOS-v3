import Darwin
import Foundation

protocol LanMatchDelegate: AnyObject {
    func onStatusChanged(_ status: String)
    func onConnected(isHost: Bool, peerIp: String)
    func onPacketReceived(_ line: String)
    func onDisconnected(_ reason: String)
}

/// Cross-platform LAN / Hotspot P2P Manager (100% wire-compatible with Android LanMatchManager.java):
/// - TCP port 24680 (newline-delimited UTF-8 frames, TCP_NODELAY, SO_NOSIGPIPE)
/// - UDP port 24681 ("LAOWU_ROOM:<ip>:24680" beacon)
/// - Parallel /24 TCP subnet probe prioritizing .1 hotspot gateway
final class LanMatchManager {
    static let tcpPort: UInt16 = 24680
    static let udpPort: UInt16 = 24681
    private static let beaconPrefix = "LAOWU_ROOM:"

    weak var delegate: LanMatchDelegate?

    private let stateLock = NSLock()
    private var active = false
    private var connected = false
    private var isHost = false

    private var serverFd: Int32 = -1
    private var clientFd: Int32 = -1
    private var udpFd: Int32 = -1

    private let sendLock = NSLock()
    private var sendQueue: [String] = []
    private let sendSem = DispatchSemaphore(value: 0)

    init(delegate: LanMatchDelegate) {
        self.delegate = delegate
    }

    var isConnected: Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        return connected
    }

    static func getLocalIpv4() -> String {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return "127.0.0.1" }
        defer { freeifaddrs(ifaddr) }

        var fallback = "127.0.0.1"
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            let flags = Int32(cur.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoop = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoop, let addr = cur.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: hostname)
                    let name = String(cString: cur.pointee.ifa_name).lowercased()
                    let isWifiOrAp = name.hasPrefix("en") || name.hasPrefix("ap") || name.hasPrefix("bridge")
                    if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || ip.hasPrefix("172.") {
                        if isWifiOrAp { return ip }
                        fallback = ip
                    }
                }
            }
            ptr = cur.pointee.ifa_next
        }
        return fallback
    }

    private static func getAllBroadcastAddresses() -> [String] {
        var set = Set<String>(["255.255.255.255"])
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0, let first = ifaddr {
            defer { freeifaddrs(ifaddr) }
            var ptr: UnsafeMutablePointer<ifaddrs>? = first
            while let cur = ptr {
                let flags = Int32(cur.pointee.ifa_flags)
                if (flags & IFF_UP) != 0 && (flags & IFF_LOOPBACK) == 0 && (flags & IFF_BROADCAST) != 0,
                   let baddr = cur.pointee.ifa_dstaddr, baddr.pointee.sa_family == UInt8(AF_INET) {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(baddr, socklen_t(baddr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        set.insert(String(cString: hostname))
                    }
                }
                ptr = cur.pointee.ifa_next
            }
        }
        return Array(set)
    }

    func startHosting() {
        stop()
        stateLock.lock()
        active = true
        isHost = true
        stateLock.unlock()

        let myIp = Self.getLocalIpv4()
        delegate?.onStatusChanged("房间已创建 · IP: \(myIp) · 等待安卓/iOS好友加入...")

        // 1. UDP beacon broadcaster
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { return }
            var yes: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
            self.stateLock.lock(); self.udpFd = fd; self.stateLock.unlock()

            let payload = "\(Self.beaconPrefix)\(myIp):\(Self.tcpPort)"
            let targets = Self.getAllBroadcastAddresses()
            payload.withCString { cstr in
                let len = Int(strlen(cstr))
                while self.isActiveAndNotConnected() {
                    for bcast in targets {
                        var addr = sockaddr_in()
                        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                        addr.sin_family = sa_family_t(AF_INET)
                        addr.sin_port = Self.tcpPort == 0 ? 0 : Self.udpPort.bigEndian
                        inet_pton(AF_INET, bcast, &addr.sin_addr)
                        withUnsafePointer(to: &addr) {
                            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                                _ = sendto(fd, cstr, len, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                            }
                        }
                    }
                    usleep(500_000)
                }
            }
            self.closeFd(&self.udpFd)
        }

        // 2. TCP accept
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let sfd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
            guard sfd >= 0 else {
                self.delegate?.onDisconnected("开房失败")
                return
            }
            var yes: Int32 = 1
            setsockopt(sfd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = Self.tcpPort.bigEndian
            addr.sin_addr.s_addr = INADDR_ANY.bigEndian

            let bindRes = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(sfd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if bindRes != 0 || listen(sfd, 2) != 0 {
                close(sfd)
                if self.isActive() { self.delegate?.onDisconnected("端口被占用或开房失败") }
                return
            }
            self.stateLock.lock(); self.serverFd = sfd; self.stateLock.unlock()

            var peerAddr = sockaddr_in()
            var peerLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let pfd = withUnsafeMutablePointer(to: &peerAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    accept(sfd, $0, &peerLen)
                }
            }
            self.closeFd(&self.serverFd)
            guard pfd >= 0 else {
                if self.isActive() { self.delegate?.onDisconnected("开房已取消") }
                return
            }
            if !self.isActive() { close(pfd); return }

            var ipBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &peerAddr.sin_addr, &ipBuf, socklen_t(INET_ADDRSTRLEN))
            self.setupPeerSocket(fd: pfd, hostRole: true, peerIp: String(cString: ipBuf))
        }
    }

    func startAutoJoin() {
        stop()
        stateLock.lock()
        active = true
        isHost = false
        stateLock.unlock()

        let myIp = Self.getLocalIpv4()
        delegate?.onStatusChanged("正在自动搜房（UDP广播 + 局域网扫描）...")

        // Strategy A: UDP listener
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { return }
            var yes: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
            var tv = timeval(tv_sec: 8, tv_usec: 0)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = Self.udpPort.bigEndian
            addr.sin_addr.s_addr = INADDR_ANY.bigEndian
            let ok = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if ok != 0 { close(fd); return }
            self.stateLock.lock(); self.udpFd = fd; self.stateLock.unlock()

            var buf = [UInt8](repeating: 0, count: 256)
            var fromAddr = sockaddr_in()
            var fromLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            while self.isActiveAndNotConnected() {
                let n = withUnsafeMutablePointer(to: &fromAddr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        recvfrom(fd, &buf, buf.count, 0, sa, &fromLen)
                    }
                }
                if n <= 0 { break }
                if let msg = String(bytes: buf[0..<n], encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   msg.hasPrefix(Self.beaconPrefix) {
                    let parts = msg.dropFirst(Self.beaconPrefix.count).split(separator: ":")
                    var hostIp = ""
                    if let first = parts.first, first.contains(".") {
                        hostIp = String(first)
                    } else {
                        var ipBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        inet_ntop(AF_INET, &fromAddr.sin_addr, &ipBuf, socklen_t(INET_ADDRSTRLEN))
                        hostIp = String(cString: ipBuf)
                    }
                    self.closeFd(&self.udpFd)
                    self.connectToIpInternal(hostIp)
                    return
                }
            }
            self.closeFd(&self.udpFd)
        }

        // Strategy B: Parallel /24 TCP probe (works across all hotspots!)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            guard myIp.contains(".") && !myIp.hasPrefix("127.") else { return }
            let comps = myIp.split(separator: ".")
            guard comps.count == 4, let myLast = Int(comps[3]) else { return }
            let prefix = "\(comps[0]).\(comps[1]).\(comps[2])."

            var candidates: [String] = []
            if myLast != 1 { candidates.append(prefix + "1") }
            for i in 2...254 where i != myLast {
                candidates.append(prefix + "\(i)")
            }

            let group = DispatchGroup()
            let workers = 16
            for w in 0..<workers {
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    defer { group.leave() }
                    var idx = w
                    while idx < candidates.count && self.isActiveAndNotConnected() {
                        let ip = candidates[idx]
                        if let fd = self.connectTcp(ip: ip, timeoutMs: 180) {
                            if self.isActiveAndNotConnected() {
                                self.setupPeerSocket(fd: fd, hostRole: false, peerIp: ip)
                                return
                            } else {
                                close(fd)
                                return
                            }
                        }
                        idx += workers
                    }
                }
            }
            _ = group.wait(timeout: .now() + 4.5)
            if self.isActiveAndNotConnected() {
                self.delegate?.onStatusChanged("未搜到房间，请确认房主已点「创建房间」或改用「输入IP加入」")
            }
        }
    }

    func connectToIp(_ ip: String) {
        stop()
        stateLock.lock()
        active = true
        isHost = false
        stateLock.unlock()
        delegate?.onStatusChanged("正在连接 \(ip) ...")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.connectToIpInternal(ip.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func connectToIpInternal(_ ip: String) {
        guard let fd = connectTcp(ip: ip, timeoutMs: 3500) else {
            if isActiveAndNotConnected() {
                delegate?.onStatusChanged("连接失败，请确认双方在同一 Wi-Fi 或热点")
            }
            return
        }
        if !isActiveAndNotConnected() { close(fd); return }
        setupPeerSocket(fd: fd, hostRole: false, peerIp: ip)
    }

    private func connectTcp(ip: String, timeoutMs: Int32) -> Int32? {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return nil }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))

        // Non-blocking connect with poll timeout
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = Self.tcpPort.bigEndian
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { close(fd); return nil }

        let res = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if res < 0 && errno != EINPROGRESS { close(fd); return nil }

        if res != 0 {
            var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let pr = poll(&pfd, 1, timeoutMs)
            if pr <= 0 { close(fd); return nil }
            var soErr: Int32 = 0
            var len = socklen_t(MemoryLayout<Int32>.size)
            getsockopt(fd, SOL_SOCKET, SO_ERROR, &soErr, &len)
            if soErr != 0 { close(fd); return nil }
        }

        _ = fcntl(fd, F_SETFL, flags & ~O_NONBLOCK)
        return fd
    }

    private func setupPeerSocket(fd: Int32, hostRole: Bool, peerIp: String) {
        stateLock.lock()
        if connected {
            stateLock.unlock()
            close(fd)
            return
        }
        connected = true
        clientFd = fd
        stateLock.unlock()

        var yes: Int32 = 1
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        closeFd(&udpFd)

        sendLock.lock()
        sendQueue.removeAll()
        sendLock.unlock()

        delegate?.onConnected(isHost: hostRole, peerIp: peerIp)

        // Writer loop
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            while self.isActiveAndConnected() {
                self.sendSem.wait()
                if !self.isActiveAndConnected() { break }
                self.sendLock.lock()
                let msg = self.sendQueue.isEmpty ? nil : self.sendQueue.removeFirst()
                self.sendLock.unlock()
                guard let line = msg else { continue }
                let data = (line + "\n").data(using: .utf8) ?? Data()
                let sent = data.withUnsafeBytes { raw -> Int in
                    guard let ptr = raw.baseAddress else { return -1 }
                    return Darwin.send(fd, ptr, data.count, 0)
                }
                if sent <= 0 { break }
            }
        }

        // Reader loop
        var buf = [UInt8](repeating: 0, count: 2048)
        var accum = Data()
        while isActive() {
            let n = recv(fd, &buf, buf.count, 0)
            if n <= 0 { break }
            accum.append(contentsOf: buf[0..<n])
            while let nl = accum.firstIndex(of: 0x0A) {
                let lineData = accum.subdata(in: 0..<nl)
                accum.removeSubrange(0...nl)
                if let str = String(data: lineData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !str.isEmpty {
                    delegate?.onPacketReceived(str)
                }
            }
        }

        stateLock.lock()
        let wasConnected = connected
        let wasActive = active
        connected = false
        stateLock.unlock()
        sendSem.signal()
        if wasConnected && wasActive {
            delegate?.onDisconnected("好友已断开连接")
        }
    }

    func send(_ line: String) {
        guard isConnected else { return }
        sendLock.lock()
        if sendQueue.count >= 64 { sendQueue.removeFirst() }
        sendQueue.append(line)
        sendLock.unlock()
        sendSem.signal()
    }

    func stop() {
        stateLock.lock()
        active = false
        connected = false
        stateLock.unlock()
        sendLock.lock()
        sendQueue.removeAll()
        sendLock.unlock()
        sendSem.signal()
        closeFd(&udpFd)
        closeFd(&serverFd)
        closeFd(&clientFd)
    }

    private func isActive() -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        return active
    }

    private func isActiveAndConnected() -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        return active && connected
    }

    private func isActiveAndNotConnected() -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        return active && !connected
    }

    private func closeFd(_ fd: inout Int32) {
        stateLock.lock()
        let val = fd
        fd = -1
        stateLock.unlock()
        if val >= 0 { close(val) }
    }
}
