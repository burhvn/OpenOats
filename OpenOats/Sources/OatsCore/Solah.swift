import Foundation

// Fork addition (burhvn/OpenOats): send each finished Meeting file to Butler on solah, which files it into the ILM
// vault and posts a review card for its action items (tracker, follow-up email draft, CRM note). Kept to this file
// plus small hooks next to the Google Drive copy, so upstream merges stay easy.

/// Where Meetings go on solah, and what Butler does with them. The token is in the Keychain (`SolahSettings.tokenAccount`).
public struct SolahSettings: Codable, Sendable, Equatable {
    public static let tokenAccount = "v2.solah.token"
    public static let defaultAddress = "https://solah.tailc6220f.ts.net/ea"

    public var enabled = false
    /// Butler's base address (over the tailnet); `/api/oats/meeting` is added.
    public var address = SolahSettings.defaultAddress
    /// File the Meeting into `~/ILM/BRAIN/Meetings/<folder>/`.
    public var fileToILM = true
    /// Post a Discord card to pick action items for the tracker, a follow-up draft and a CRM note.
    public var reviewActions = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SolahSettings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? d.address
        fileToILM = try c.decodeIfPresent(Bool.self, forKey: .fileToILM) ?? d.fileToILM
        reviewActions = try c.decodeIfPresent(Bool.self, forKey: .reviewActions) ?? d.reviewActions
    }
}

/// What solah has of a Meeting: the `meetingFileHash` last sent. A Rename or Re-process changes it and it is sent again.
public struct SolahCopy: Codable, Sendable, Equatable {
    public var sentHash: String?
    public init(sentHash: String? = nil) { self.sentHash = sentHash }
}

public struct SolahReply: Decodable, Sendable, Equatable {
    public var status: String?
    /// Relative to `~/ILM`, e.g. `BRAIN/Meetings/Solah/2026-12-09 - Hamzah - Dev Check-in.md`.
    public var path: String?
    public var card: Bool?
}

/// Posts Meeting files to Butler.
public struct SolahClient: Sendable {
    public var settings: SolahSettings
    public var token: String
    public var client: CloudClient

    public init(settings: SolahSettings, token: String, session: URLSession = URLSession(configuration: .ephemeral)) {
        self.settings = settings
        self.token = token
        client = CloudClient(backend: "solah", session: session)
        client.attempts = 3
    }

    func url(_ path: String) throws -> URL {
        let base = settings.address.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: #"/+$"#, with: "", options: .regularExpression)
        guard let url = URL(string: base + path), ["http", "https"].contains(url.scheme ?? "") else { throw CloudError.badAddress(settings.address) }
        return url
    }

    func makeRequest(_ path: String) throws -> URLRequest {
        var request = URLRequest(url: try url(path), timeoutInterval: 120)
        request.setValue(token, forHTTPHeaderField: "x-oats-token")
        return request
    }

    /// Sends one Meeting file; Butler is idempotent per `x_openoats_meeting`.
    public func send(markdown: String) async throws -> SolahReply {
        var request = try makeRequest("/api/oats/meeting")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["markdown": markdown, "fileToILM": settings.fileToILM, "reviewActions": settings.reviewActions]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await client.send(request)
        return (try? JSONDecoder().decode(SolahReply.self, from: data)) ?? SolahReply()
    }

    /// Settings › Test: the address answers and accepts the token.
    public func ping() async throws {
        _ = try await client.send(try makeRequest("/api/oats/ping"))
    }
}

extension MeetingFolder {
    /// The Meeting file and its version, if this finished Meeting is marked for solah and solah lacks that version.
    public func solahPending() -> (file: URL, hash: String)? {
        guard let status = try? readStatus(), status.state == .done, let copy = status.solah,
              let path = status.meetingFile, FileManager.default.fileExists(atPath: path) else { return nil }
        let hash = status.meetingFileHash ?? "sent"
        return copy.sentHash == hash ? nil : (URL(fileURLWithPath: path), hash)
    }

    /// Records the version solah now has, so it isn't sent again.
    public func recordSolahSend(hash: String) throws {
        try updateStatus { $0.solah?.sentHash = hash }
    }
}
