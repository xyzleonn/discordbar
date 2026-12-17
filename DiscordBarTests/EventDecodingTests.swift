import Testing
import Foundation
@testable import DiscordBar

struct EventDecodingTests {
    @Test func voiceSettingsUpdateFixture() throws {
        let json = #"{"cmd":"DISPATCH","evt":"VOICE_SETTINGS_UPDATE","data":{"mute":true,"deaf":false,"input":{"volume":49.8},"mode":{"type":"VAD"}}}"#
        let msg = try RPCCoding.decoder.decode(RPCMessage<VoiceSettings>.self, from: Data(json.utf8))
        #expect(msg.data == VoiceSettings(mute: true, deaf: false))
    }

    @Test func channelWithNullDataDecodesToNil() throws {
        let json = #"{"cmd":"GET_SELECTED_VOICE_CHANNEL","data":null,"nonce":"n"}"#
        let msg = try RPCCoding.decoder.decode(RPCMessage<ChannelInfo>.self, from: Data(json.utf8))
        #expect(msg.data == nil)
    }

    @Test func channelFixture() throws {
        let json = #"{"cmd":"GET_SELECTED_VOICE_CHANNEL","data":{"id":"5","guild_id":"7","name":"General","type":2,"voice_states":[]},"nonce":"n"}"#
        let msg = try RPCCoding.decoder.decode(RPCMessage<ChannelInfo>.self, from: Data(json.utf8))
        #expect(msg.data == ChannelInfo(id: "5", name: "General", type: 2))
    }

    @Test func envelopeToleratesUnknownEventAndBrokenJSON() {
        let unknown = #"{"cmd":"DISPATCH","evt":"SOMETHING_NEW","data":{"x":1}}"#
        #expect((try? RPCCoding.decoder.decode(RPCEnvelope.self, from: Data(unknown.utf8)))?.evt == "SOMETHING_NEW")
        #expect((try? RPCCoding.decoder.decode(RPCEnvelope.self, from: Data("{not json".utf8))) == nil)
    }

    @Test func subscribeRequestCarriesEvtAndSnakeCase() throws {
        let data = try RPCCoding.encoder.encode(RPCRequest(cmd: "SUBSCRIBE", args: EmptyArgs(), nonce: "n", evt: "VOICE_SETTINGS_UPDATE"))
        let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(obj["evt"] as? String == "VOICE_SETTINGS_UPDATE")
        #expect(obj["cmd"] as? String == "SUBSCRIBE")
    }
}

struct VoiceCommandEncodingTests {
    private func object(_ v: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: RPCCoding.encoder.encode(v)) as? [String: Any])
    }

    @Test func hangUpEncodesExplicitNullChannel() throws {
        let args = try object(SelectVoiceChannelArgs(channelId: nil))
        #expect(args.keys.contains("channel_id"))
        #expect(args["channel_id"] is NSNull)
    }

    @Test func voiceSettingsArgsSendOnlySetFields() throws {
        let args = try object(VoiceSettingsArgs(mute: true))
        #expect(args["mute"] as? Bool == true)
        #expect(args["deaf"] == nil)
    }
}
