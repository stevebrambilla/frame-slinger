import Foundation
import Testing
@testable import FrameSlinger

struct SamsungProtocolTests {
    @Test func parses2023FrameTVInfoJSON() throws {
        let json = """
        {
          "device": {
            "FrameTVSupport": "true",
            "TokenAuthSupport": "true",
            "duid": "uuid:11112222-3333-4444-5555-666677778888",
            "modelName": "QN55LS03BAFXZC",
            "name": "Living Room &amp; Den Frame",
            "wifiMac": "AA:BB:CC:DD:EE:FF"
          },
          "id": "uuid:11112222-3333-4444-5555-666677778888"
        }
        """

        let result = try SamsungTVInfoClient.parseInfoResponse(Data(json.utf8), host: "192.168.1.42")
        #expect(result.isFrameTV == true)
        #expect(result.tv.id == "uuid:11112222-3333-4444-5555-666677778888")
        #expect(result.tv.name == "Living Room & Den Frame")
        #expect(result.tv.modelName == "QN55LS03BAFXZC")
        #expect(result.tv.port == 8002)
        #expect(result.tv.tokenAuthSupported == true)
        #expect(result.tv.macAddress == "AA:BB:CC:DD:EE:FF")
    }

    @Test func parsesStringifiedIsSupportCapabilities() throws {
        let json = """
        {
          "device": {
            "duid": "uuid:frame-support-test",
            "modelName": "QN65LS03B",
            "name": "Studio Frame"
          },
          "isSupport": "{\\"FrameTVSupport\\":\\"true\\",\\"TokenAuthSupport\\":\\"true\\"}"
        }
        """

        let result = try SamsungTVInfoClient.parseInfoResponse(Data(json.utf8), host: "192.168.1.99")
        #expect(result.isFrameTV == true)
        #expect(result.tv.tokenAuthSupported == true)
    }

    @Test func buildsD2DUploadFrameWithBigEndianHeaderLength() throws {
        let imageBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        let frame = try SamsungArtProtocol.buildD2DUploadFrame(
            imageData: imageBytes,
            secKey: "secret-key-123",
            fileType: "jpg"
        )

        #expect(frame.count > 4 + imageBytes.count)
        let headerLen = frame.prefix(4).withUnsafeBytes { raw in
            UInt32(bigEndian: raw.load(as: UInt32.self))
        }
        let headerSlice = frame[4..<(4 + Int(headerLen))]
        let bodySlice = frame[(4 + Int(headerLen))...]

        #expect(Data(bodySlice) == imageBytes)

        let headerJSON = try #require(try JSONSerialization.jsonObject(with: Data(headerSlice)) as? [String: Any])
        #expect(headerJSON["num"] as? Int == 0)
        #expect(headerJSON["total"] as? Int == 1)
        #expect(headerJSON["fileLength"] as? Int == imageBytes.count)
        #expect(headerJSON["fileType"] as? String == "jpg")
        #expect(headerJSON["secKey"] as? String == "secret-key-123")
        #expect(headerJSON["version"] as? String == "0.0.1")
    }

    @Test func parsesReadyToUseWithStringifiedConnInfoAndSecuredFlag() {
        let message = """
        {
          "event": "d2d_service_message",
          "data": "{\\"event\\":\\"ready_to_use\\",\\"conn_info\\":\\"{\\\\\\"ip\\\\\\":\\\\\\"192.168.1.42\\\\\\",\\\\\\"port\\\\\\":54321,\\\\\\"key\\\\\\":\\\\\\"abc123\\\\\\",\\\\\\"secured\\\\\\":true}\\"}"
        }
        """

        let event = SamsungArtProtocol.parseIncomingMessage(message, fallbackHost: "192.168.1.42")
        #expect(
            event == .readyToUse(
                SamsungArtProtocol.D2DConnectionInfo(
                    ip: "192.168.1.42",
                    port: 54321,
                    secKey: "abc123",
                    secured: true
                )
            )
        )
    }

    @Test func buildsSendImageAndSelectImageEnvelopes() throws {
        let sendText = try SamsungArtProtocol.makeSendImageMessage(
            fileSize: 2048,
            matte: .none,
            requestID: "req-1",
            connectionID: 99999
        )
        let outer = try #require(try JSONSerialization.jsonObject(with: Data(sendText.utf8)) as? [String: Any])
        #expect(outer["method"] as? String == "ms.channel.emit")
        let params = try #require(outer["params"] as? [String: Any])
        #expect(params["event"] as? String == "art_app_request")
        let innerStr = try #require(params["data"] as? String)
        let inner = try #require(try JSONSerialization.jsonObject(with: Data(innerStr.utf8)) as? [String: Any])
        #expect(inner["request"] as? String == "send_image")
        #expect(inner["request_id"] as? String == "req-1")
        #expect(inner["id"] as? String == "req-1")
        #expect(inner["matte_id"] as? String == "none")
        #expect(inner["file_size"] as? Int == 2048)

        let selectText = try SamsungArtProtocol.makeSelectImageMessage(contentID: "MY_F0012", show: true, requestID: "req-2")
        let selectOuter = try #require(try JSONSerialization.jsonObject(with: Data(selectText.utf8)) as? [String: Any])
        let selectParams = try #require(selectOuter["params"] as? [String: Any])
        let selectInnerStr = try #require(selectParams["data"] as? String)
        let selectInner = try #require(try JSONSerialization.jsonObject(with: Data(selectInnerStr.utf8)) as? [String: Any])
        #expect(selectInner["request"] as? String == "select_image")
        #expect(selectInner["content_id"] as? String == "MY_F0012")
        #expect(selectInner["show"] as? Bool == true)
    }

    @Test func extractsSSDPResponderHostFromLocationHeader() {
        let ssdp = """
        HTTP/1.1 200 OK\r
        CACHE-CONTROL: max-age=1800\r
        LOCATION: http://192.168.1.77:9197/dmr\r
        ST: urn:samsung.com:device:RemoteControlReceiver:1\r
        """
        #expect(TVDiscoveryService.extractLocationHost(fromSSDPResponse: ssdp) == "192.168.1.77")
    }

    @Test func parsesGetMatteListAndNormalizesBurgundyQuirk() {
        let message = """
        {
          "event": "d2d_service_message",
          "data": "{\\"event\\":\\"get_matte_list\\",\\"matte_type_list\\":\\"[{\\\\\\"matte_type\\\\\\":\\\\\\"none\\\\\\"},{\\\\\\"matte_type\\\\\\":\\\\\\"modern\\\\\\"},{\\\\\\"matte_type\\\\\\":\\\\\\"shadowbox\\\\\\"}]\\",\\"matte_color_list\\":\\"[{\\\\\\"color\\\\\\":\\\\\\"polar\\\\\\"},{\\\\\\"color\\\\\\":\\\\\\"burgandy\\\\\\"}]\\"}"
        }
        """

        let event = SamsungArtProtocol.parseIncomingMessage(message, fallbackHost: "192.168.1.42")
        guard case .matteList(let catalog) = event else {
            Issue.record("Expected .matteList event, got \(event)")
            return
        }
        #expect(catalog.matteTypes == ["none", "modern", "shadowbox"])
        #expect(catalog.matteColors == ["polar", "burgandy"])

        let matte = MatteOption(style: .shadowbox, color: .burgandy)
        #expect(matte.samsungMatteID == "shadowbox_burgandy")
        #expect(matte.samsungMatteID(supportedColorIDs: catalog.matteColors) == "shadowbox_burgandy")
        #expect(matte.samsungMatteID(supportedColorIDs: ["polar", "burgundy"]) == "shadowbox_burgundy")

        let terracotta = MatteOption(style: .modernThin, color: .redorange)
        #expect(terracotta.samsungMatteID == "modernthin_redorange")
        #expect(terracotta.samsungMatteID(supportedColorIDs: ["polar", "terracotta"]) == "modernthin_terracotta")

        // Landscape-only styles must fall back to shadowbox for portrait_matte_id.
        let wide = MatteOption(style: .modernWide, color: .polar)
        #expect(wide.samsungMatteID == "modernwide_polar")
        #expect(wide.samsungPortraitMatteID(supportedColorIDs: nil) == "shadowbox_polar")
    }
}
