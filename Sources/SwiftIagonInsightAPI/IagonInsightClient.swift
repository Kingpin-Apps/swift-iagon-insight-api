import Foundation
import OpenAPIRuntime
import OpenAPIURLSession
import HTTPTypes

/// A Cardano network served by Iagon Insight.
///
/// Each case maps to a server URL declared in the Iagon Insight OpenAPI document.
/// One API key works on every network.
public enum Network: Sendable, CaseIterable {
    /// The Cardano mainnet (`https://mainnet.insight.iagon.com`).
    case mainnet
    /// The Cardano pre-production testnet (`https://preprod.insight.iagon.com`).
    case preprod
    /// The Cardano preview testnet (`https://preview.insight.iagon.com`).
    case preview

    /// Returns the base URL for this network as declared in the OpenAPI document.
    /// - Throws: An error if the URL cannot be constructed from the generated spec.
    public func url() throws -> URL {
        switch self {
            case .mainnet:
                return try Servers.Server1.url()
            case .preprod:
                return try Servers.Server2.url()
            case .preview:
                return try Servers.Server3.url()
        }
    }
}

/// A client middleware that sends the API key as a bearer token.
package struct AuthenticationMiddleware: Sendable {
    private let authorization: String

    /// Creates a new middleware.
    /// - Parameter apiKey: The Iagon Insight API key.
    package init(apiKey: String) { self.authorization = "Bearer \(apiKey)" }
}

extension AuthenticationMiddleware: ClientMiddleware {
    package func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        request.headerFields[.authorization] = authorization
        return try await next(request, body, baseURL)
    }
}

/// A configured Iagon Insight API client.
///
/// `IagonInsight` wires together a network selection, an API key and the generated
/// OpenAPI `Client`. Call any operation on ``client`` to make a request:
///
/// ```swift
/// let api = try IagonInsight(network: .mainnet, apiKey: "...")
/// let tip = try await api.client.getBlocksLatest().ok.body.json
/// ```
///
/// Every request carries the key in the `Authorization: Bearer` header.
///
/// This package covers Iagon's native Insight API (`/v1`). For its
/// Blockfrost-compatible API use `SwiftBlockfrostAPI` with
/// `BlockfrostProvider.iagonInsight`; for its Koios-compatible API use `SwiftKoios`
/// with a `basePath` of `https://<network>.insight.iagon.com/koios/v1`.
public struct IagonInsight: Sendable {
    /// The default environment variable read for the API key.
    public static let defaultEnvironmentVariable = "IAGON_API_KEY"

    /// The generated OpenAPI client. Every Insight endpoint is a method here.
    public let client: Client
    /// The network this client is configured for.
    public let network: Network
    /// The API key used to authenticate requests.
    public let apiKey: String

    /// Creates a new Iagon Insight client.
    ///
    /// The API key is the `apiKey` argument if given, else the value of the
    /// environment variable named by `environmentVariable`.
    ///
    /// - Parameters:
    ///   - network: The Cardano network to target. Determines the default base URL.
    ///   - apiKey: The Iagon Insight API key. If `nil`, it is read from `environmentVariable`.
    ///   - basePath: Optional override for the base URL. When `nil`, the URL comes from `network`.
    ///   - environmentVariable: The environment variable to read when `apiKey` is `nil`.
    ///     Defaults to `IAGON_API_KEY`. Pass `nil` to disable the lookup.
    ///   - client: Optional pre-built generated `Client`, for tests with a mock transport.
    /// - Throws: ``IagonInsightError/missingAPIKey(_:)`` if no key can be resolved, or
    ///   ``IagonInsightError/invalidBasePath(_:)`` if `basePath` is malformed.
    public init(
        network: Network,
        apiKey: String? = nil,
        basePath: String? = nil,
        environmentVariable: String? = IagonInsight.defaultEnvironmentVariable,
        client: Client? = nil
    ) throws {
        self.network = network

        if let apiKey, !apiKey.isEmpty {
            self.apiKey = apiKey
        } else if let environmentVariable,
                  let value = ProcessInfo.processInfo.environment[environmentVariable],
                  !value.isEmpty {
            self.apiKey = value
        } else if let environmentVariable {
            throw IagonInsightError.missingAPIKey("Environment variable \(environmentVariable) is not set or empty.")
        } else {
            throw IagonInsightError.missingAPIKey("No API key provided and no environment variable specified.")
        }

        let serverURL: URL
        if let basePath {
            guard let url = URL(string: basePath), url.scheme != nil else {
                throw IagonInsightError.invalidBasePath("Invalid base path: \(basePath)")
            }
            serverURL = url
        } else {
            guard let url = try? network.url() else {
                throw IagonInsightError.invalidBasePath("Could not determine server URL for network \(network).")
            }
            serverURL = url
        }

        self.client = client ?? Client(
            serverURL: serverURL,
            transport: URLSessionTransport(),
            middlewares: [AuthenticationMiddleware(apiKey: self.apiKey)]
        )
    }
}
