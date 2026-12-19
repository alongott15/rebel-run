import Foundation
import Observation

/// Runs, guided sessions and fitness trials recorded without signal wait here and upload later.
/// The server ignores repeats thanks to each item's client_id, so retrying is always safe.
@MainActor
@Observable
final class Outbox {
    static let shared = Outbox()

    struct Item: Codable, Identifiable, Equatable {
        var kind: String          // run | session | trial
        var path: String          // API path to POST to
        var clientId: String
        /// The pilot who recorded it: items only ever upload to that account.
        var userId: String
        var body: Data            // JSON object
        var queuedAt: Date
        var id: String { "\(kind):\(clientId)" }
    }

    enum Outcome: Equatable { case drop, stop }

    private(set) var items: [Item] = []
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var syncing = false

    init(fileURL: URL? = nil) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.fileURL = fileURL ?? dir.appendingPathComponent("outbox.json")
        if let data = try? Data(contentsOf: self.fileURL), let saved = try? JSONDecoder().decode([Item].self, from: data) {
            items = saved
        }
    }

    func count(for userId: String?) -> Int { items.filter { $0.userId == userId }.count }

    func enqueue(kind: String, path: String, json: [String: Any], userId: String) {
        guard let clientId = json["client_id"] as? String,
              let body = try? JSONSerialization.data(withJSONObject: json) else { return }
        let item = Item(kind: kind, path: path, clientId: clientId, userId: userId, body: body, queuedAt: Date())
        guard !items.contains(where: { $0.id == item.id }) else { return }
        items.append(item)
        persist()
    }

    func clear() {
        items = []
        persist()
    }

    /// What to do with a queued item after an upload attempt failed with `error`.
    nonisolated static func outcome(for error: Error) -> Outcome {
        guard let e = error as? APIError else { return .stop }
        switch e {
        case .network, .noServer: return .stop
        case .decoding: return .drop          // the server took it; the response just didn't parse
        case let .server(status, _, _):
            if status == 401 || status == 429 || status >= 500 { return .stop }
            return (400..<500).contains(status) ? .drop : .stop
        }
    }

    /// Uploads the signed-in pilot's queued items, oldest first. Returns how many the server accepted.
    @discardableResult
    func sync(api: APIClient, userId: String) async -> Int {
        guard !syncing, items.contains(where: { $0.userId == userId }) else { return 0 }
        syncing = true
        defer { syncing = false }
        var saved = 0
        for item in items where item.userId == userId {
            guard let json = (try? JSONSerialization.jsonObject(with: item.body)) as? [String: Any] else {
                remove(item)
                continue
            }
            do {
                let _: Empty = try await api.postJSON(item.path, json: json)
                saved += 1
                remove(item)
            } catch {
                switch Self.outcome(for: error) {
                case .drop: remove(item)
                case .stop: return saved
                }
            }
        }
        return saved
    }

    private func remove(_ item: Item) {
        items.removeAll { $0.id == item.id }
        persist()
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(items).write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // Storage full or unavailable: the items stay in memory until the next launch.
        }
    }
}
