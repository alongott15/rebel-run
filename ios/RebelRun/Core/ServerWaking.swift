import Foundation
import Observation

/// Free servers (e.g. Render's free plan) sleep when idle and take up to a minute to wake.
/// Any request still waiting after a few seconds turns this on, so the app can say why it's slow.
@MainActor
@Observable
final class ServerWaking {
    static let shared = ServerWaking()
    static let delay: Duration = .seconds(4)

    @ObservationIgnored private var timers: [UUID: Task<Void, Never>] = [:]
    private var slow: Set<UUID> = []

    var isWaking: Bool { !slow.isEmpty }

    func started(_ id: UUID) {
        timers[id] = Task { [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            self?.slow.insert(id)
        }
    }

    func finished(_ id: UUID) {
        timers.removeValue(forKey: id)?.cancel()
        slow.remove(id)
    }
}
