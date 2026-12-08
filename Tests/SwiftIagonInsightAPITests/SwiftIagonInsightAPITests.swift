import Foundation
import Testing
@testable import SwiftIagonInsightAPI

@Suite("Client configuration")
struct ConfigurationTests {
    @Test("Each network maps to its documented server")
    func networkURLs() throws {
        #expect(try Network.mainnet.url().absoluteString == "https://mainnet.insight.iagon.com")
        #expect(try Network.preprod.url().absoluteString == "https://preprod.insight.iagon.com")
        #expect(try Network.preview.url().absoluteString == "https://preview.insight.iagon.com")
    }

    @Test("An explicit key is used")
    func explicitKey() throws {
        let api = try IagonInsight(network: .preprod, apiKey: "abc", environmentVariable: nil)
        #expect(api.apiKey == "abc")
        #expect(api.network == .preprod)
    }

    @Test("A missing key throws")
    func missingKey() {
        #expect(throws: IagonInsightError.self) {
            try IagonInsight(network: .mainnet, environmentVariable: "IAGON_TEST_UNSET_VARIABLE")
        }
        #expect(throws: IagonInsightError.self) {
            try IagonInsight(network: .mainnet, apiKey: "", environmentVariable: nil)
        }
    }

    @Test("A malformed base path throws")
    func invalidBasePath() {
        #expect(throws: IagonInsightError.self) {
            try IagonInsight(network: .mainnet, apiKey: "abc", basePath: "not a url")
        }
    }

    @Test("Requests carry the key as a bearer token")
    func bearerHeader() async throws {
        let (api, transport) = try exampleClient(apiKey: "secret-value")
        _ = try await api.client.getHealth()
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer secret-value")
    }
}

@Suite("Decoding documented examples")
struct DecodingTests {
    @Test("Health")
    func health() async throws {
        let (api, _) = try exampleClient()
        let body = try await api.client.getHealth().ok.body.json
        #expect(body.success == true)
    }

    @Test("Latest block")
    func latestBlock() async throws {
        let (api, _) = try exampleClient()
        let block = try #require(try await api.client.getBlocksLatest().ok.body.json.data)
        #expect(block.hash?.count == 64)
        #expect((block.blockNo ?? 0) > 0)
    }

    @Test("Transaction UTxOs decode assets as a map keyed by unit")
    func txUTxOs() async throws {
        let (api, _) = try exampleClient()
        let data = try #require(
            try await api.client.getTxsTxHashUtxos(path: .init(txHash: String(repeating: "0", count: 64)))
                .ok.body.json.data
        )
        let assets = try #require(data.inputs?.compactMap { $0.value?.assets }.first)
        #expect(!assets.additionalProperties.isEmpty)
        #expect(assets.additionalProperties.keys.allSatisfy { $0.count >= 56 })
    }

    @Test("A datum decodes as exact LedgerJSON")
    func datum() async throws {
        let (api, _) = try exampleClient()
        let data = try #require(
            try await api.client.getDatumDatumHash(path: .init(datumHash: String(repeating: "0", count: 64)))
                .ok.body.json.data
        )
        guard case .object(let fields) = try #require(data.value) else {
            Issue.record("datum value is not a JSON object")
            return
        }
        #expect(fields["constructor"] != nil)
    }

    @Test("Transaction metadata decodes as LedgerJSON")
    func metadata() async throws {
        let (api, _) = try exampleClient()
        let items = try #require(
            try await api.client.getTxsTxHashMetadata(path: .init(txHash: String(repeating: "0", count: 64)))
                .ok.body.json.data
        )
        #expect(items.contains { $0.jsonMetadata != nil })
    }

    @Test("Submit sends the CBOR in the body")
    func submit() async throws {
        let (api, transport) = try exampleClient()
        let result = try await api.client.postTxSubmit(body: .json(.init(tx: "84a4"))).ok.body.json
        #expect(result.data?.txHash?.count == 64)
        let sent = try #require(transport.lastBody)
        let json = try JSONSerialization.jsonObject(with: sent) as? [String: String]
        #expect(json?["tx"] == "84a4")
    }

    @Test("An error response decodes as ErrorResponse")
    func errorResponse() async throws {
        let (api, _) = try exampleClient(status: 401)
        let error = try await api.client.getBlocksLatest().unauthorized.body.json
        #expect(error.success == false)
        #expect(error.error?.isEmpty == false)
    }
}
