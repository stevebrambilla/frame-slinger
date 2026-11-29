import Foundation
import Testing
@testable import FrameSlinger

struct TVStorageTests {
    @Test func mergesDiscoveredTVAndPreservesTokenAcrossDHCPChange() {
        let suite = "ca.brambilla.FrameSlingerTests.\(UUID().uuidString)"
        let storage = TVStorage(suiteName: suite)
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }

        let initial = FrameTV(
            id: "uuid:living-room",
            name: "Living Room Frame",
            modelName: "QN55LS03B",
            host: "192.168.1.50",
            port: 8002,
            tokenAuthSupported: true,
            macAddress: "AA:BB:CC:DD:EE:FF",
            authToken: "saved-token-999",
            lastSeenAt: Date(timeIntervalSince1970: 100)
        )
        storage.upsert(initial, select: true)

        // Same TV rediscovered at a new DHCP IP without a token in the discovery payload.
        let rediscovered = FrameTV(
            id: "uuid:living-room",
            name: "Living Room Frame",
            modelName: "QN55LS03B",
            host: "192.168.1.88",
            port: 8002,
            tokenAuthSupported: true,
            macAddress: "AA:BB:CC:DD:EE:FF",
            authToken: nil,
            lastSeenAt: Date(timeIntervalSince1970: 200)
        )

        let merged = storage.mergeDiscovered([rediscovered])
        #expect(merged.tvs.count == 1)
        #expect(merged.tvs.first?.host == "192.168.1.88")
        #expect(merged.tvs.first?.authToken == "saved-token-999")
        #expect(merged.selectedID == "uuid:living-room")
    }
}
