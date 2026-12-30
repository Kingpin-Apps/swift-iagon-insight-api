# SwiftIagonInsightAPI

A Swift client for [Iagon Insight](https://insight.iagon.com), a hosted Cardano API. It is generated from Iagon's OpenAPI document with [swift-openapi-generator](https://github.com/apple/swift-openapi-generator).

Iagon Insight serves the chain over HTTP, so you need no node of your own. This package covers its native Insight API (`/v1`, 77 operations): network and genesis, blocks, epochs and protocol parameters, UTxOs and balances, transactions (including submit and evaluate), assets and policies, stake accounts, pools, governance, scripts, datums and metadata.

Iagon also serves a Blockfrost-compatible API (`/api/v0`) and a Koios-compatible API (`/koios/v1`). This package does not cover them. Use [SwiftBlockfrostAPI](https://github.com/Kingpin-Apps/swift-blockfrost-api) (`BlockfrostProvider.iagonInsight`) and [SwiftKoios](https://github.com/Kingpin-Apps/swift-koios) (`basePath`) for those.

To use Iagon through the `ChainContext` protocol (UTxOs, protocol parameters, submit and the rest), use `IagonInsightChainContext` in [SwiftCardanoChain](https://github.com/Kingpin-Apps/swift-cardano-chain), which is built on this package.

## Requirements

- Swift 6.0 or later (Xcode 16 or later)
- iOS 14, macOS 13, watchOS 7 or tvOS 14
- An Iagon Insight API key

## Installation

```swift
.package(url: "https://github.com/Kingpin-Apps/swift-iagon-insight-api.git", from: "0.2.0"),
```

```swift
.product(name: "SwiftIagonInsightAPI", package: "swift-iagon-insight-api"),
```

## Authentication

Every request sends the key as `Authorization: Bearer <key>`. One key works on every network.

The key comes from the `apiKey` argument. If you leave it out, the client reads the `IAGON_API_KEY` environment variable. To read a different variable, pass `environmentVariable:`. To turn the lookup off, pass `environmentVariable: nil`.

If no key is found, the initialiser throws `IagonInsightError.missingAPIKey` before it sends a request.

## Networks

| `Network` | Server |
|---|---|
| `.mainnet` | `https://mainnet.insight.iagon.com` |
| `.preprod` | `https://preprod.insight.iagon.com` |
| `.preview` | `https://preview.insight.iagon.com` |

One key works on all three. To use another server, pass `basePath:`.

## Quick Start

```swift
import SwiftIagonInsightAPI

let api = try IagonInsight(network: .mainnet)   // reads IAGON_API_KEY
// or: try IagonInsight(network: .preprod, apiKey: "your-key")

// The chain tip
let tip = try await api.client.getBlocksLatest().ok.body.json
print(tip.data?.blockNo ?? 0)

// The UTxOs at an address, 100 at a time
let page = try await api.client.getUtxosAddressAddress(
    path: .init(address: "addr1..."),
    query: .init(limit: 100, offset: 0)
).ok.body.json
print(page.data?.count ?? 0, page.pagination?.hasMore ?? false)
```

Every operation is a method on `api.client`. Its name comes from the route, without the `/v1` prefix: `GET /v1/governance/proposals` is `getGovernanceProposals`.

## Operation Groups

| Group | Operations | Examples |
|---|---:|---|
| Network | 3 | `getHealth`, `getNetwork`, `getGenesis` |
| Blocks | 7 | `getBlocksLatest`, `getBlocksHashOrNumber`, `getBlocksSlotSlot` |
| Epochs | 7 | `getEpochsLatest`, `getEpochsLatestParameters`, `getEpochsNumberStakesPoolId` |
| Addresses | 9 | `getUtxosAddressAddress`, `getAssetsBalanceStakeStakeKey`, `getOutputsAddressAddress` |
| Assets | 5 | `getAssetsAsset`, `getAssetsAssetHistory`, `getPoliciesPolicyIdAssets` |
| Transactions | 13 | `getTxTxHash`, `getTxsTxHashCbor`, `postTxSubmit`, `postTxEvaluate` |
| Accounts | 8 | `getAccountsStakeAddress`, `getAccountsStakeAddressRewards` |
| Pools | 12 | `getPools`, `getPoolsPoolId`, `getPoolsPoolIdVotes` |
| Governance | 5 | `getGovernanceProposals`, `getGovernanceDreps`, `getGovernanceDrepsDrepIdVotes` |
| Scripts | 7 | `getScriptsScriptHash`, `getScriptsScriptHashCbor`, `getDatumDatumHash` |
| Metadata | 1 | `getMetadataTxsLabelsLabel` |

Submit and evaluate take the transaction as CBOR hex in a JSON body:

```swift
let sent = try await api.client.postTxSubmit(body: .json(.init(tx: signedCBORHex))).ok.body.json
print(sent.data?.txHash ?? "")
```

Free-form ledger JSON (datums, redeemers, transaction metadata and native scripts) decodes as `LedgerJSON`. `LedgerJSON` holds every integer up to 38 digits, and up to 2^128 − 1, exactly. A longer one becomes `.inexactNumber`, which refuses to encode. Read the CBOR form of the value when you need all its digits. Lovelace amounts and cost models decode as exact integers too.

## Paging

List routes take `limit` (1 to 100, default 20) and `offset` (0 to 100,000). Some also take `order` (`asc` or `desc`; newest first by default). The response has a `pagination` object with `limit`, `offset`, `total` and `hasMore`:

```swift
var offset = 0
var proposalIDs: [String] = []
while true {
    let page = try await api.client.getGovernanceProposals(
        query: .init(limit: 100, offset: offset)
    ).ok.body.json
    proposalIDs += (page.data ?? []).compactMap(\.proposalId)
    guard page.pagination?.hasMore == true else { break }
    offset += 100
}
```

Because of the offset limit, a list longer than about 100,000 rows cannot be read to the end.

## Errors

Every operation returns an `Output` enum with one case per documented status. Use `.ok` to get the success body. If the response has another status, `.ok` throws, and the error includes that status. To handle a status yourself, switch on the output:

```swift
switch try await api.client.getTxTxHash(path: .init(txHash: hash)) {
case .ok(let ok):
    print(try ok.body.json.data?.blockNo ?? 0)
case .notFound:
    print("Not on chain (yet)")
case .tooManyRequests(let limited):
    print("Slow down:", try limited.body.json.error ?? "")
case let other:
    print("Failed:", other)
}
```

Every 4xx body decodes as `ErrorResponse` (`success: false` and an `error` message). The statuses mean:

| Status | Meaning |
|---|---|
| 400 | A parameter is malformed; the message says which |
| 401 | The key is missing or wrong |
| 402 | The account has no credits left |
| 403 | The key cannot use this route |
| 404 | Nothing was found |
| 425 | Submit only: the node's mempool was full. Wait for the `Retry-After` time (about one block), check whether the transaction got in, then send it again |
| 429 | Rate limit or daily credit limit reached; wait for the `Retry-After` time |

Network failures come through as errors from the transport (`URLSession`).

## Untrusted Answers and Redirects

The default client sends requests through `GuardedTransport`. It:

- follows a redirect only on the same scheme, host and port, so your API key never reaches another server
- keeps no cache on disk or in memory
- throws for JSON nested more than 128 levels deep, which could otherwise exhaust the stack
- drops repeated `Content-Type` parameters, which would otherwise stop the process
- throws for a path value of `.` or `..`, which would change the route

A `Client` you build yourself does not get this by default. Give it `GuardedTransport()`, or `GuardedTransport(wrapping: yourTransport)` (your own transport then decides about redirects and caching).

## Testing

```bash
just test       # offline unit tests
just live-test  # read-only tests against mainnet and preview
```

`just live-test` runs:

```bash
op run --env-file ~/.secrets.env -- env IAGON_LIVE_TESTS=1 swift test --filter Live
```

`op run` gets `IAGON_API_KEY` from 1Password for that command only. The live tests only read: they never submit a transaction. Without `IAGON_LIVE_TESTS=1` and a key, they are skipped, so `swift test` makes no network requests.

No key is stored in the repository, and a test fails if one is committed.

## The Bundled Spec

`Sources/SwiftIagonInsightAPI/openapi.json` is built from Iagon's document (`scripts/upstream-openapi.json`) by `scripts/fix-openapi.py`. Iagon's schemas were inferred from example responses, so the script:

- keeps only the `/v1` routes (the example-inferred datum schemas on the other routes crash the generator)
- turns maps that were inferred as one property per asset unit, policy ID or metadata label into real maps
- points Plutus datums, redeemers, transaction metadata and native script JSON at `LedgerJSON` (exact numbers)
- types properties whose example was `null`
- gives every 4xx response an `ErrorResponse` schema
- drops `_v1` from operation IDs (`getHealth`, not `getV1Health`)

To refresh it, save Iagon's latest document as `scripts/upstream-openapi.json`, then run `just fix-spec` and `just test`.

## Known Limitations

- Iagon's schemas come from example responses, not a formal description. A field whose example was missing or `null` can have a type that is wrong in some responses. The live sweep tests check the busiest routes against real mainnet data. Other routes have not been checked against live data.
- The `spent_by` shape on address outputs (`tx_hash` and `slot_no`) comes from the spec example. It has not been seen live.
- Preprod is not covered by the live tests. On preview they read only the tip, the protocol parameters and one address's UTxOs.
- There is no route for one governance proposal by id, no votes route per proposal, and no constitutional committee route. Votes are listed per DRep and per pool only.
- DRep and pool stake are served one DRep or one pool at a time. There is no route for a whole stake distribution.
- The DRep route gives an anchor URL but no anchor hash.
- There is no KES period route.
- Submit and evaluate are not covered by the live tests, because they need a real transaction.

## License

MIT. See [LICENSE](LICENSE).
