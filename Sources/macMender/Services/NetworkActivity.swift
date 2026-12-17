import Foundation
import Network

/// The default path is local information. No probe runs without a user-chosen host.
@MainActor
final class NetworkActivity: ObservableObject {
    @Published private(set) var route = "Checking connection…"
    @Published private(set) var latency: String?
    @Published private(set) var samples: [Double] = []
    private var monitor: NWPathMonitor?
    private var probe: Task<Void, Never>?

    func start(host: String) {
        stop()
        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            let label = path.availableInterfaces.filter { path.usesInterfaceType($0.type) }.map(\.name).joined(separator: ", ")
            let status = path.status == .satisfied ? "Connected • " + label : "No active route"
            Task { @MainActor in self?.route = status }
        }
        monitor.start(queue: DispatchQueue(label: "macMender.path"))
        guard let url = Self.endpoint(host) else { return }
        probe = Task { [weak self] in
            let config = URLSessionConfiguration.ephemeral
            config.httpCookieStorage = nil
            config.urlCredentialStorage = nil
            config.urlCache = nil
            config.timeoutIntervalForResource = 5
            let client = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
            defer { client.invalidateAndCancel() }
            while !Task.isCancelled {
                var request = URLRequest(url: url)
                request.httpMethod = "HEAD"
                let start = ProcessInfo.processInfo.systemUptime
                do {
                    _ = try await client.data(for: request)
                    guard !Task.isCancelled else { return }
                    let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
                    self?.latency = String(format: "%.0f ms", ms)
                    let points = self?.samples ?? []
                    self?.samples = Array((points + [ms]).suffix(60))
                } catch {
                    if !Task.isCancelled { self?.latency = "Unavailable" }
                }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        probe?.cancel()
        probe = nil
        latency = nil
        samples = []
    }

    nonisolated static func endpoint(_ host: String) -> URL? {
        guard !host.isEmpty, host.count < 254, host.contains("."),
              host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ part in
                  (1...63).contains(part.count) && part.first != "-" && part.last != "-" &&
                  part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
              }) else { return nil }
        return URL(string: "https://" + host + "/")
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
