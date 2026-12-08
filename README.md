# SwiftIagonInsightAPI

A Swift client for the [Iagon Insight](https://insight.iagon.com) Cardano API, generated from Iagon's OpenAPI document with [swift-openapi-generator](https://github.com/apple/swift-openapi-generator).

It covers Iagon's native Insight API (`/v1`, 77 operations): blocks, epochs, UTxOs, balances, transactions (including submit and evaluate), assets, policies, accounts, pools, governance, scripts, datums and metadata.

Iagon also serves a Blockfrost-compatible API (`/api/v0`) and a Koios-compatible API (`/koios/v1`). Use those through [SwiftBlockfrostAPI](https://github.com/Kingpin-Apps/swift-blockfrost-api) (`BlockfrostProvider.iagonInsight`) and [SwiftKoios](https://github.com/Kingpin-Apps/swift-koios) (`basePath`).

## Requirements

- Swift 6.0 or later (Xcode 16 or later)
- iOS 14, macOS 13, watchOS 7 or tvOS 14

## Installation

```swift
.package(url: "https://github.com/Kingpin-Apps/swift-iagon-insight-api.git", from: "0.1.0"),
```

```swift
.product(name: "SwiftIagonInsightAPI", package: "swift-iagon-insight-api"),
```

## Usage

```swift
import SwiftIagonInsightAPI

let api = try IagonInsight(network: .mainnet, apiKey: "your-key")
// Or leave out apiKey to read IAGON_API_KEY from the environment.

let tip = try await api.client.getBlocksLatest().ok.body.json
print(tip.data?.blockNo ?? 0)

let utxos = try await api.client.getUtxosAddressAddress(path: .init(address: "addr1..."))
```

Networks: `.mainnet` and `.preprod`. Iagon does not serve preview. The key is sent as `Authorization: Bearer <key>`.

## The bundled spec

`Sources/SwiftIagonInsightAPI/openapi.json` is built from Iagon's document (`scripts/upstream-openapi.json`) by `scripts/fix-openapi.py`. Iagon's schemas were inferred from example responses, so the script:

- keeps only the `/v1` routes (the example-inferred datum schemas on the other routes crash the generator),
- turns maps that were inferred as one property per asset unit, policy ID or metadata label into real maps,
- points Plutus datums, redeemers, transaction metadata and native script JSON at `LedgerJSON` (exact numbers),
- types properties whose example was `null`,
- gives every 4xx response an `ErrorResponse` schema,
- drops `_v1` from operation IDs (`getHealth`, not `getV1Health`).

To refresh: save Iagon's latest document as `scripts/upstream-openapi.json`, then run `just fix-spec` and `just test`.

## Testing

```bash
just test       # offline unit tests
just live-test  # read-only smoke tests against mainnet
```

`just live-test` reads `IAGON_API_KEY` through `op run --env-file ~/.secrets.env`. No key is stored in the repository; a test fails if one is committed.

## License

MIT. See [LICENSE](LICENSE).
