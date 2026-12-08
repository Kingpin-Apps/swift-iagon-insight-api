import Foundation
import HTTPTypes
import OpenAPIRuntime
@testable import SwiftIagonInsightAPI

/// The bundled OpenAPI document, read from the source tree.
enum Spec {
    static let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Sources/SwiftIagonInsightAPI/openapi.json")

    nonisolated(unsafe) static let document: [String: Any] = {
        let data = try! Data(contentsOf: url)
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }()

    /// The documented example body for an operation and status code.
    static func example(operationID: String, status: String) -> Data? {
        let paths = document["paths"] as! [String: [String: Any]]
        for item in paths.values {
            for case let operation as [String: Any] in item.values
            where operation["operationId"] as? String == operationID {
                let responses = operation["responses"] as? [String: Any]
                let response = responses?[status] as? [String: Any]
                let content = response?["content"] as? [String: Any]
                let json = content?["application/json"] as? [String: Any]
                guard let example = json?["example"] else { return nil }
                return try? JSONSerialization.data(withJSONObject: example)
            }
        }
        return nil
    }
}

/// Answers every request with the operation's documented example, and records
/// the last request it saw.
final class ExampleTransport: ClientTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _lastRequest: HTTPRequest?
    private var _lastBody: Data?
    let status: Int

    init(status: Int = 200) { self.status = status }

    var lastRequest: HTTPRequest? { lock.withLock { _lastRequest } }
    var lastBody: Data? { lock.withLock { _lastBody } }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var sent: Data?
        if let body { sent = try await Data(collecting: body, upTo: 1 << 20) }
        lock.withLock {
            _lastRequest = request
            _lastBody = sent
        }
        guard let example = Spec.example(operationID: operationID, status: String(status)) else {
            return (HTTPResponse(status: .notFound), nil)
        }
        return (
            HTTPResponse(status: .init(code: status), headerFields: [.contentType: "application/json"]),
            HTTPBody(example)
        )
    }
}

/// A client whose requests go through the authentication middleware to an
/// ``ExampleTransport``.
func exampleClient(status: Int = 200, apiKey: String = "test-key") throws -> (IagonInsight, ExampleTransport) {
    let transport = ExampleTransport(status: status)
    let client = Client(
        serverURL: try Network.mainnet.url(),
        transport: transport,
        middlewares: [AuthenticationMiddleware(apiKey: apiKey)]
    )
    return (try IagonInsight(network: .mainnet, apiKey: apiKey, client: client), transport)
}
