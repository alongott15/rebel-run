import Foundation

enum APIError: LocalizedError, Equatable {
    case noServer
    case network
    case server(status: Int, code: String, message: String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .noServer: return "Set your Rebel Run server first."
        case .network: return "No signal from base — check your connection."
        case let .server(_, _, message): return message
        case .decoding: return "The server sent something unexpected. Is it running the latest Rebel Run?"
        }
    }

    var status: Int? { if case let .server(s, _, _) = self { return s }; return nil }
    var code: String? { if case let .server(_, c, _) = self { return c }; return nil }
}

struct ServerError: Decodable { let error: String?; let message: String? }
struct Empty: Decodable {}

/// HTTP client for the Rebel Run API.
/// Session + CSRF cookies live in the Keychain; every mutating request echoes the CSRF token.
final class APIClient {
    static let shared = APIClient()

    private let session: URLSession
    let jar = CookieJar()
    private static let serverKey = "serverURL"

    let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        // Free hosting (e.g. Render) sleeps when idle and needs up to a minute to wake up.
        config.timeoutIntervalForRequest = 75
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    var baseURL: URL? {
        get { UserDefaults.standard.string(forKey: Self.serverKey).flatMap(URL.init(string:)) }
        set {
            UserDefaults.standard.set(newValue?.absoluteString, forKey: Self.serverKey)
            if let u = newValue { jar.bind(to: u) }
        }
    }

    /// Validates and normalises a user-entered server address. HTTPS is required except for local development.
    static func normalise(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if !s.contains("://") { s = "https://" + s }
        guard var comps = URLComponents(string: s), let host = comps.host, !host.isEmpty else { return nil }
        let local = host == "localhost" || host == "127.0.0.1" || host.hasSuffix(".local")
        guard comps.scheme == "https" || (comps.scheme == "http" && local) else { return nil }
        comps.path = ""
        comps.query = nil
        comps.fragment = nil
        return comps.url
    }

    // MARK: requests

    func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try await send("GET", path, query: query, body: Optional<String>.none)
    }

    func post<T: Decodable, B: Encodable>(_ path: String, _ body: B) async throws -> T {
        try await send("POST", path, body: body)
    }

    func post<T: Decodable>(_ path: String) async throws -> T {
        try await send("POST", path, body: Optional<String>.none)
    }

    func put<T: Decodable, B: Encodable>(_ path: String, _ body: B) async throws -> T {
        try await send("PUT", path, body: body)
    }

    func patch<T: Decodable, B: Encodable>(_ path: String, _ body: B) async throws -> T {
        try await send("PATCH", path, body: body)
    }

    func delete<T: Decodable>(_ path: String) async throws -> T {
        try await send("DELETE", path, body: Optional<String>.none)
    }

    /// Sends a raw JSON object with exactly the given keys (profile patches, plan input, WebAuthn payloads).
    /// Use `NSNull()` for an explicit null.
    func postJSON<T: Decodable>(_ path: String, json: [String: Any], method: String = "POST") async throws -> T {
        let data = try JSONSerialization.data(withJSONObject: json)
        return try await perform(method: method, path: path, query: [], body: data, contentType: "application/json", retry: true)
    }

    func upload<T: Decodable>(_ path: String, fileData: Data, filename: String, fields: [String: String]) async throws -> T {
        let boundary = "RebelRun-\(UUID().uuidString)"
        var body = Data()
        func line(_ s: String) { body.append(Data(s.utf8)) }
        for (k, v) in fields {
            line("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n")
        }
        let safeName = filename.replacingOccurrences(of: "\"", with: "")
        line("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\nContent-Type: application/gpx+xml\r\n\r\n")
        body.append(fileData)
        line("\r\n--\(boundary)--\r\n")
        return try await perform(method: "POST", path: path, query: [], body: body,
                                 contentType: "multipart/form-data; boundary=\(boundary)", retry: true)
    }

    func download(_ path: String) async throws -> Data {
        let (data, _) = try await raw(method: "GET", path: path, query: [], body: nil, contentType: nil)
        return data
    }

    private func send<T: Decodable, B: Encodable>(_ method: String, _ path: String, query: [URLQueryItem] = [], body: B?) async throws -> T {
        var data: Data?
        if let body { data = try encoder.encode(body) }
        return try await perform(method: method, path: path, query: query, body: data,
                                 contentType: data == nil ? nil : "application/json", retry: true)
    }

    /// Like `postJSON` but returns the raw JSON object (WebAuthn options are passed through untouched).
    func postJSONObject(_ path: String, json: [String: Any]) async throws -> [String: Any] {
        let body = try JSONSerialization.data(withJSONObject: json)
        let data = try await performData(method: "POST", path: path, query: [], body: body, contentType: "application/json", retry: true)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.decoding("Expected a JSON object")
        }
        return obj
    }

    private func perform<T: Decodable>(method: String, path: String, query: [URLQueryItem], body: Data?, contentType: String?, retry: Bool) async throws -> T {
        let data = try await performData(method: method, path: path, query: query, body: body, contentType: contentType, retry: retry)
        if T.self == Empty.self { return Empty() as! T }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding(String(describing: error))
        }
    }

    /// Sends the request; on a CSRF rejection refreshes the token once (GET /auth/config) and retries.
    private func performData(method: String, path: String, query: [URLQueryItem], body: Data?, contentType: String?, retry: Bool) async throws -> Data {
        do {
            return try await raw(method: method, path: path, query: query, body: body, contentType: contentType).0
        } catch let APIError.server(status, _, message) where status == 403 && message.contains("CSRF") && retry && method != "GET" {
            _ = try await raw(method: "GET", path: "/auth/config", query: [], body: nil, contentType: nil)
            return try await raw(method: method, path: path, query: query, body: body, contentType: contentType).0
        }
    }

    private func raw(method: String, path: String, query: [URLQueryItem], body: Data?, contentType: String?) async throws -> (Data, HTTPURLResponse) {
        guard let base = baseURL else { throw APIError.noServer }
        // Allow "path?x=y" as well as explicit query items.
        var pathOnly = path
        var items = query
        if let q = path.firstIndex(of: "?") {
            pathOnly = String(path[..<q])
            items = (URLComponents(string: "x" + path[q...])?.queryItems ?? []) + query
        }
        var comps = URLComponents(url: base.appendingPathComponent("api" + pathOnly), resolvingAgainstBaseURL: false)!
        if !items.isEmpty { comps.queryItems = items }
        guard let url = comps.url else { throw APIError.noServer }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("RebelRun-iOS/1.0", forHTTPHeaderField: "User-Agent")
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let cookie = jar.cookieHeader { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
        if method != "GET", let csrf = jar.csrfToken { req.setValue(csrf, forHTTPHeaderField: "X-CSRF-Token") }
        req.httpBody = body
        let data: Data
        let response: URLResponse
        // A server on this Mac or network never naps, so only remote ones get the "waking" notice.
        let watch: UUID? = ServerWaking.isLocal(url.host) ? nil : UUID()
        if let watch { await ServerWaking.shared.started(watch) }
        do {
            (data, response) = try await session.data(for: req)
            if let watch { await ServerWaking.shared.finished(watch) }
        } catch {
            if let watch { await ServerWaking.shared.finished(watch) }
            throw APIError.network
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.network }
        jar.update(from: http, url: url)
        guard (200..<300).contains(http.statusCode) else {
            let err = try? decoder.decode(ServerError.self, from: data)
            throw APIError.server(status: http.statusCode, code: err?.error ?? "error",
                                  message: err?.message ?? "Request failed (\(http.statusCode)).")
        }
        return (data, http)
    }
}
