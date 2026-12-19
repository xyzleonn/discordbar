import Foundation

enum RPCError: Error, LocalizedError {
    case notConnected
    case timeout
    case closed(code: Int?, message: String?)
    case server(code: Int?, message: String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: "Not connected to Discord"
        case .timeout: "Discord did not answer in time"
        case .closed(let code, let message): "Discord closed the connection (\(code.map(String.init) ?? "?")): \(message ?? "-")"
        case .server(let code, let message): "Discord error \(code.map(String.init) ?? "?"): \(message)"
        case .decoding(let what): "Unexpected response: \(what)"
        }
    }
}

// MARK: Wire types

struct Handshake: Encodable { let v = 1; let clientId: String }

struct RPCRequest<Args: Encodable>: Encodable {
    let cmd: String
    let args: Args
    let nonce: String
    var evt: String?
}

enum RPCCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.keyEncodingStrategy = .convertToSnakeCase; return e
    }()
    static let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d
    }()
}

struct EmptyArgs: Encodable {}

struct RPCEnvelope: Decodable {
    let cmd: String?
    let evt: String?
    let nonce: String?
}

struct RPCMessage<T: Decodable>: Decodable {
    let cmd: String?
    let evt: String?
    let nonce: String?
    let data: T?
}

struct ServerErrorData: Decodable {
    let code: Int?
    let message: String?
}

struct CloseData: Decodable {
    let code: Int?
    let message: String?
}

/// A subscribed event (DISPATCH). Unknown events are passed through, never crash.
struct RPCEvent: Sendable {
    let name: String
    let raw: Data
}

// MARK: Commands

struct DiscordIdentity: Decodable, Equatable, Sendable {
    let id: String
    let username: String?
}
struct ReadyData: Decodable { let user: DiscordIdentity? }
struct AuthorizeArgs: Encodable { let clientId: String; let scopes: [String] }
struct AuthorizeData: Decodable { let code: String }
struct AuthenticateArgs: Encodable { let accessToken: String }
struct AuthenticateData: Decodable {
    let user: DiscordIdentity?
    let scopes: [String]?
}

struct VoiceSettings: Decodable, Equatable {
    var mute: Bool?
    var deaf: Bool?
}

struct SubscribeData: Decodable { let evt: String }

/// Subset of the Get Channel response. Voice channels and DMs both fit.
struct ChannelInfo: Decodable, Equatable {
    let id: String
    let name: String?
    let type: Int?
}

/// Names the events we subscribe to.
enum RPCEventName {
    static let voiceSettingsUpdate = "VOICE_SETTINGS_UPDATE"
    static let voiceChannelSelect = "VOICE_CHANNEL_SELECT"
    static let notificationCreate = "NOTIFICATION_CREATE"
    static let currentUserUpdate = "CURRENT_USER_UPDATE"
}

// MARK: Voice control commands

/// Only non-nil fields are sent; Discord updates just those.
struct VoiceSettingsArgs: Encodable {
    var mute: Bool?
    var deaf: Bool?
}

/// `channel_id: null` hangs up, so the key must be encoded explicitly as null.
struct SelectVoiceChannelArgs: Encodable {
    var channelId: String?
    enum CodingKeys: String, CodingKey { case channelId }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if let channelId { try c.encode(channelId, forKey: .channelId) } else { try c.encodeNil(forKey: .channelId) }
    }
}

// MARK: Notifications

struct NotificationData: Decodable {
    struct Message: Decodable {
        struct Author: Decodable { let username: String?; let globalName: String? }
        let id: String?
        let author: Author?
    }
    let channelId: String?
    let message: Message?
    let title: String?
    let body: String?
}
