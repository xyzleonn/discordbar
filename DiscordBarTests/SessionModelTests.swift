import Testing
import Foundation
@testable import DiscordBar

struct SessionModelTests {
    private let channel = ChannelInfo(id: "1", name: "General", type: 2)

    @Test func connectedWithoutChannelIsIdle() {
        var m = SessionModel(); m.phase = .connected
        #expect(m.state == .idle)
    }

    @Test func inVoiceReflectsMuteAndDeaf() {
        var m = SessionModel(); m.phase = .connected
        m.setChannel(channel)
        m.apply(VoiceSettings(mute: true, deaf: false))
        #expect(m.state == .inVoice(channel: "General", muted: true, deafened: false))
        m.apply(VoiceSettings(mute: true, deaf: true))
        #expect(m.state == .inVoice(channel: "General", muted: true, deafened: true))
    }

    @Test func partialSettingsKeepOtherField() {
        var m = SessionModel()
        m.apply(VoiceSettings(mute: true, deaf: nil))
        m.apply(VoiceSettings(mute: nil, deaf: true))
        #expect(m.muted && m.deafened)
    }

    @Test func callTimerRestartsOnlyOnChannelChange() {
        var m = SessionModel()
        let t0 = Date(timeIntervalSince1970: 100)
        m.setChannel(channel, now: t0)
        m.setChannel(channel, now: Date(timeIntervalSince1970: 200))
        #expect(m.callStartedAt == t0)
        m.setChannel(ChannelInfo(id: "2", name: "AFK", type: 2), now: Date(timeIntervalSince1970: 300))
        #expect(m.callStartedAt == Date(timeIntervalSince1970: 300))
        m.setChannel(nil)
        #expect(m.callStartedAt == nil)
    }

    @Test func disconnectClearsVoiceAndSetsPhase() {
        var m = SessionModel(); m.phase = .connected
        m.setChannel(channel)
        m.disconnected(.discordNotRunning)
        #expect(m.state == .discordNotRunning)
        #expect(m.channel == nil)
    }

    @Test func unnamedChannelFallsBackToCall() {
        var m = SessionModel(); m.phase = .connected
        m.setChannel(ChannelInfo(id: "9", name: nil, type: 1))
        #expect(m.state == .inVoice(channel: "Call", muted: false, deafened: false))
    }

    @Test func iconSymbolsAreDistinct() {
        let states: [ConnectionState] = [
            .idle, .notConfigured,
            .inVoice(channel: "x", muted: false, deafened: false),
            .inVoice(channel: "x", muted: true, deafened: false),
            .inVoice(channel: "x", muted: true, deafened: true),
        ]
        #expect(Set(states.map(MenuBarIcon.symbol(for:))).count == states.count)
    }
}
