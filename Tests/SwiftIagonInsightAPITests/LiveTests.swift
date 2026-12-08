import Foundation
import Testing
@testable import SwiftIagonInsightAPI

/// Read-only smoke tests against the real Iagon Insight API.
///
/// They run only when `IAGON_LIVE_TESTS=1` and the key is in the environment,
/// so `swift test` stays offline by default. Keys come from 1Password:
///
/// ```bash
/// just live-test
/// ```
enum Live {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["IAGON_LIVE_TESTS"] == "1"
            && !(ProcessInfo.processInfo.environment[IagonInsight.defaultEnvironmentVariable] ?? "").isEmpty
    }
}

@Suite("Live mainnet", .enabled(if: Live.isEnabled))
struct LiveMainnetTests {
    let api = try! IagonInsight(network: .mainnet)

    @Test("Health")
    func health() async throws {
        let body = try await api.client.getHealth().ok.body.json
        #expect(body.success == true)
    }

    @Test("Latest block, then its transactions")
    func latestBlock() async throws {
        let block = try #require(try await api.client.getBlocksLatest().ok.body.json.data)
        let hash = try #require(block.hash)
        #expect(hash.count == 64)
        #expect((block.blockNo ?? 0) > 13_000_000)
        _ = try await api.client.getBlocksHashOrNumber(path: .init(hashOrNumber: hash)).ok.body.json
    }

    @Test("Network and latest epoch")
    func network() async throws {
        _ = try await api.client.getNetwork().ok.body.json
        let epoch = try #require(try await api.client.getEpochsLatest().ok.body.json.data)
        #expect((epoch.tip?.epoch ?? 0) > 500)
    }

    @Test("A bad key answers 401 with ErrorResponse")
    func badKey() async throws {
        let bad = try IagonInsight(network: .mainnet, apiKey: "not-a-real-key", environmentVariable: nil)
        let error = try await bad.client.getBlocksLatest().unauthorized.body.json
        #expect(error.success == false)
    }
}

/// Decodes real responses for the routes whose published schemas were inferred
/// from a single example, to catch shapes the example did not show.
@Suite("Live mainnet sweep", .enabled(if: Live.isEnabled))
struct LiveMainnetSweepTests {
    let api = try! IagonInsight(network: .mainnet)

    @Test("Recent transactions, their UTxOs and metadata, and an output address")
    func transactions() async throws {
        let txs = try #require(try await api.client.getBlocksLatestTxs().ok.body.json.data?.txs)
        #expect(!txs.isEmpty)
        for hash in txs.prefix(5) {
            _ = try await api.client.getTxTxHash(path: .init(txHash: hash)).ok.body.json
            let utxos = try await api.client.getTxsTxHashUtxos(path: .init(txHash: hash)).ok.body.json
            _ = try await api.client.getTxsTxHashMetadata(path: .init(txHash: hash)).ok.body.json
            if let address = utxos.data?.outputs?.first?.address {
                _ = try await api.client.getUtxosAddressAddress(
                    path: .init(address: address), query: .init(limit: 10)
                ).ok.body.json
            }
        }
    }

    @Test("Protocol parameters, pools and governance proposals")
    func chainState() async throws {
        _ = try await api.client.getEpochsLatestParameters().ok.body.json
        let pools = try await api.client.getPools(query: .init(limit: 10)).ok.body.json
        #expect(pools.data?.isEmpty == false)
        _ = try await api.client.getGovernanceProposals(query: .init(limit: 10)).ok.body.json
    }
}

/// Preview is served too, with the same key.
@Suite("Live preview", .enabled(if: Live.isEnabled))
struct LivePreviewTests {
    let api = try! IagonInsight(network: .preview)

    /// A preview wallet that holds test ada.
    static let fundedAddress =
        "addr_test1qr8frtqv805mpvnpq0pqunpk4jqgapp5rp9slj899n7tkwvvf509ychrk8j0tjsazxgpmq8ytaz63nyt7qjlp3mrcn3sk7a5tm"

    @Test("Tip, protocol parameters and a funded address")
    func preview() async throws {
        #expect(try await api.client.getHealth().ok.body.json.success == true)
        let block = try #require(try await api.client.getBlocksLatest().ok.body.json.data)
        #expect((block.blockNo ?? 0) > 1_000_000)
        _ = try await api.client.getEpochsLatestParameters().ok.body.json
        let utxos = try #require(
            try await api.client.getUtxosAddressAddress(
                path: .init(address: Self.fundedAddress), query: .init(limit: 10)
            ).ok.body.json.data
        )
        #expect(!utxos.isEmpty)
    }
}
