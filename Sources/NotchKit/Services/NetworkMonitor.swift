import Foundation
import Network

/// Says when the internet goes away and when it's back. Short drops (waking up, changing Wi-Fi)
/// are waited out, so only a real one is mentioned. Sends nothing.
@MainActor
final class NetworkMonitor {
    var onChange: ((_ online: Bool) -> Void)?
    private var monitor: NWPathMonitor?
    private var settle: Task<Void, Never>?
    /// What was last said; online until told otherwise, so starting up online says nothing.
    private var saidOnline = true
    static let patience: Duration = .seconds(5)

    func start() {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { @Sendable [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor [weak self] in self?.pathChanged(online: online) }
        }
        monitor.start(queue: .global(qos: .utility))
        self.monitor = monitor
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        settle?.cancel()
        saidOnline = true
    }

    func pathChanged(online: Bool, patience: Duration = NetworkMonitor.patience) {
        settle?.cancel()
        guard online != saidOnline else { return }
        settle = Task { [weak self] in
            try? await Task.sleep(for: patience)
            guard !Task.isCancelled, let self else { return }
            self.saidOnline = online
            self.onChange?(online)
        }
    }
}
