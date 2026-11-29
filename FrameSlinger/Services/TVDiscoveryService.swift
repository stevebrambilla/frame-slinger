import Darwin
import Foundation

actor TVDiscoveryService {
    private let infoClient: SamsungTVInfoClient

    init(infoClient: SamsungTVInfoClient = SamsungTVInfoClient()) {
        self.infoClient = infoClient
    }

    /// Discovers Samsung Frame TVs on the local network using SSDP multicast followed by `/api/v2/` capability checks.
    func discoverFrameTVs(
        additionalCandidateHosts: [String] = [],
        listenDuration: TimeInterval = 2.0
    ) async -> [FrameTV] {
        let ssdpHosts = await Task.detached(priority: .userInitiated) {
            Self.runSSDPSearch(listenDuration: listenDuration)
        }.value

        var candidateHosts = Set(ssdpHosts)
        for host in additionalCandidateHosts where !host.isEmpty {
            candidateHosts.insert(host)
        }

        let client = infoClient
        let discovered: [FrameTV] = await withTaskGroup(of: FrameTV?.self) { group in
            for host in candidateHosts {
                group.addTask {
                    guard let result = try? await client.probe(host: host),
                          result.isFrameTV else {
                        return nil
                    }
                    return result.tv
                }
            }

            var tvsByID: [String: FrameTV] = [:]
            for await tv in group {
                if let tv {
                    tvsByID[tv.id] = tv
                }
            }
            return Array(tvsByID.values)
        }

        return discovered.sorted { lhs, rhs in
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    /// Directly probes a manually entered IP address or hostname.
    func probeManualHost(_ host: String) async throws -> FrameTV {
        let result = try await infoClient.probe(host: host)
        guard result.isFrameTV else {
            throw SamsungTVInfoError.notAFrameTV(
                name: result.tv.name,
                model: result.tv.modelName
            )
        }
        return result.tv
    }

    // MARK: - SSDP Multicast

    private nonisolated static func runSSDPSearch(listenDuration: TimeInterval) -> Set<String> {
        let sock = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { return [] }
        defer { Darwin.close(sock) }

        var reuse: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var ttl: UInt8 = 2
        setsockopt(sock, IPPROTO_IP, IP_MULTICAST_TTL, &ttl, socklen_t(MemoryLayout<UInt8>.size))

        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = 0
        bindAddr.sin_addr = in_addr(s_addr: INADDR_ANY)

        let bindResult = withUnsafePointer(to: &bindAddr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                Darwin.bind(sock, saPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { return [] }

        var destAddr = sockaddr_in()
        destAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        destAddr.sin_family = sa_family_t(AF_INET)
        destAddr.sin_port = CFSwapInt16HostToBig(1900)
        inet_pton(AF_INET, "239.255.255.250", &destAddr.sin_addr)

        let searchTargets = [
            "urn:samsung.com:device:RemoteControlReceiver:1",
            "urn:dial-multiscreen-org:service:dial:1",
            "ssdp:all",
        ]

        let interfaceAddresses = activeIPv4InterfaceAddresses()

        func sendSearchPackets() {
            for target in searchTargets {
                let message =
                    "M-SEARCH * HTTP/1.1\r\n" +
                    "HOST: 239.255.255.250:1900\r\n" +
                    "MAN: \"ssdp:discover\"\r\n" +
                    "MX: 2\r\n" +
                    "ST: \(target)\r\n\r\n"
                guard let payload = message.data(using: .utf8) else { continue }

                if interfaceAddresses.isEmpty {
                    sendDatagram(sock: sock, data: payload, to: &destAddr)
                } else {
                    for var ifAddr in interfaceAddresses {
                        setsockopt(
                            sock,
                            IPPROTO_IP,
                            IP_MULTICAST_IF,
                            &ifAddr,
                            socklen_t(MemoryLayout<in_addr>.size)
                        )
                        sendDatagram(sock: sock, data: payload, to: &destAddr)
                    }
                }
            }
        }

        sendSearchPackets()

        var discoveredHosts: Set<String> = []
        let deadline = Date().addingTimeInterval(listenDuration)
        var buffer = [UInt8](repeating: 0, count: 4096)

        while Date() < deadline {
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { break }

            var pfd = pollfd(fd: sock, events: Int16(POLLIN), revents: 0)
            let timeoutMs = Int32(min(max(remaining * 1000.0, 10.0), 250.0))
            let ready = Darwin.poll(&pfd, 1, timeoutMs)
            if ready <= 0 { continue }

            var senderAddr = sockaddr_in()
            var senderLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let received = buffer.withUnsafeMutableBytes { bufPtr in
                withUnsafeMutablePointer(to: &senderAddr) { addrPtr in
                    addrPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        Darwin.recvfrom(sock, bufPtr.baseAddress, bufPtr.count, 0, saPtr, &senderLen)
                    }
                }
            }

            guard received > 0 else { continue }

            let packetText = String(decoding: buffer[0..<received], as: UTF8.self)
            var addrCopy = senderAddr.sin_addr
            var ipCString = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            if inet_ntop(AF_INET, &addrCopy, &ipCString, socklen_t(INET_ADDRSTRLEN)) != nil {
                let senderIP = String(decoding: ipCString.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                if !senderIP.isEmpty {
                    discoveredHosts.insert(senderIP)
                }
            }

            if let locationHost = extractLocationHost(fromSSDPResponse: packetText) {
                discoveredHosts.insert(locationHost)
            }
        }

        return discoveredHosts
    }

    private nonisolated static func sendDatagram(sock: Int32, data: Data, to addr: inout sockaddr_in) {
        data.withUnsafeBytes { rawBuf in
            withUnsafePointer(to: &addr) { addrPtr in
                addrPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                    _ = Darwin.sendto(
                        sock,
                        rawBuf.baseAddress,
                        rawBuf.count,
                        0,
                        saPtr,
                        socklen_t(MemoryLayout<sockaddr_in>.size)
                    )
                }
            }
        }
    }

    private nonisolated static func activeIPv4InterfaceAddresses() -> [in_addr] {
        var ifaddrsPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrsPtr) == 0, let first = ifaddrsPtr else { return [] }
        defer { freeifaddrs(ifaddrsPtr) }

        var results: [in_addr] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isMulticast = (flags & IFF_MULTICAST) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            guard isUp, isMulticast, !isLoopback,
                  let addr = current.pointee.ifa_addr,
                  addr.pointee.sa_family == sa_family_t(AF_INET) else {
                continue
            }

            let sin = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
            results.append(sin.sin_addr)
        }
        return results
    }

    nonisolated static func extractLocationHost(fromSSDPResponse response: String) -> String? {
        for line in response.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.lowercased().hasPrefix("location:") {
                let value = trimmed.dropFirst("location:".count)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: value), let host = url.host, !host.isEmpty {
                    return host
                }
            }
        }
        return nil
    }
}
