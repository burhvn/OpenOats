import Foundation
@testable import OatsCore
import Testing

/// Fork addition: the solah (Butler) send's wire contract, its settings and which Meetings are pending.
@Suite struct SolahTests {
    func client(_ stub: StubHTTP, address: String? = nil, fileToILM: Bool = true, review: Bool = true) -> SolahClient {
        var settings = SolahSettings()
        settings.enabled = true
        settings.address = address ?? "https://\(stub.host)/ea/"
        settings.fileToILM = fileToILM
        settings.reviewActions = review
        var client = SolahClient(settings: settings, token: "tok", session: stub.session)
        client.client.sleep = { _ in }
        return client
    }

    func body(_ request: URLRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]) ?? [:]
    }

    @Test func postsTheMeetingFileWithTokenAndSwitches() async throws {
        let stub = StubHTTP { _, _ in json(["ok": true, "status": "filed", "path": "BRAIN/Meetings/Solah/x.md", "card": true]) }
        let reply = try await client(stub, review: false).send(markdown: "---\nx_openoats_meeting: \"m1\"\n---\n")

        #expect(reply == SolahReply(status: "filed", path: "BRAIN/Meetings/Solah/x.md", card: true))
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://\(stub.host)/ea/api/oats/meeting")
        #expect(request.value(forHTTPHeaderField: "x-oats-token") == "tok")
        let sent = body(request)
        #expect(sent["markdown"] as? String == "---\nx_openoats_meeting: \"m1\"\n---\n")
        #expect(sent["fileToILM"] as? Bool == true)
        #expect(sent["reviewActions"] as? Bool == false)
    }

    @Test func badTokenIsReportedNotRetried() async throws {
        let stub = StubHTTP { _, _ in json(["ok": false, "error": "bad token"], status: 401) }
        await #expect(throws: CloudError.invalidKey(backend: "solah")) { try await client(stub).ping() }
        #expect(stub.requests.count == 1)
        #expect(stub.requests.first?.url?.path == "/ea/api/oats/ping")
    }

    @Test func rejectsANonHTTPAddress() async throws {
        let stub = StubHTTP { _, _ in json([:]) }
        await #expect(throws: CloudError.badAddress("solah.local")) { try await client(stub, address: "solah.local").ping() }
    }

    @Test func oldSettingsDecodeWithSolahOffAndDefaultsOn() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"askToRecordCalls":false}"#.utf8))
        #expect(old.solah == SolahSettings())
        #expect(!old.solah.enabled && old.solah.fileToILM && old.solah.reviewActions)
        #expect(old.solah.address == SolahSettings.defaultAddress)
    }

    @Test func pendingUntilTheCurrentVersionIsSent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("solah-\(UUID().uuidString)")
        let folder = MeetingFolder(url: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("2026-12-09-1100-sync.md")
        try Data("# Sync".utf8).write(to: file)
        var status = MeetingStatus(state: .done, startedAt: Date())
        status.meetingFile = file.path
        status.meetingFileHash = "h1"
        try folder.writeStatus(status)

        #expect(folder.solahPending() == nil, "not marked: finished while sending was off")
        try folder.updateStatus { $0.solah = SolahCopy() }
        #expect(folder.solahPending()?.hash == "h1")
        try folder.recordSolahSend(hash: "h1")
        #expect(folder.solahPending() == nil)
        try folder.updateStatus { $0.meetingFileHash = "h2" } // Rename or Re-process
        #expect(folder.solahPending()?.file == file)
    }
}
