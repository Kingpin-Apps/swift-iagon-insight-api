# ``SwiftIagonInsightAPI``

A Swift client for Iagon Insight's native Cardano API.

## Overview

Iagon Insight is a hosted Cardano API, so you need no node of your own. This package is a
client for its native Insight API (`/v1`, 77 operations), generated from Iagon's OpenAPI
document. It covers network and genesis, blocks, epochs and protocol parameters, UTxOs and
balances, transactions (including submit and evaluate), assets and policies, stake accounts,
pools, governance, scripts, datums and metadata.

Create an ``IagonInsight`` client for a ``Network``, then call any generated operation on its
`client`:

```swift
import SwiftIagonInsightAPI

let api = try IagonInsight(network: .mainnet)   // reads IAGON_API_KEY
let tip = try await api.client.getBlocksLatest().ok.body.json
print(tip.data?.blockNo ?? 0)
```

Iagon serves ``Network/mainnet`` and ``Network/preprod``. It does not serve preview.

The API key is sent as a bearer token. It comes from the `apiKey` argument or the
`IAGON_API_KEY` environment variable (``IagonInsight/defaultEnvironmentVariable``). One key
works on both networks.

Free-form ledger JSON (datums, redeemers, metadata, native scripts) decodes as ``LedgerJSON``,
which keeps numbers exact.

Iagon's Blockfrost-compatible (`/api/v0`) and Koios-compatible (`/koios/v1`) APIs are not part
of this package. To read the chain through the `ChainContext` protocol, use
`IagonInsightChainContext` in SwiftCardanoChain, which is built on this client.

## Topics

### Essentials

- <doc:Getting-Started>
- <doc:Paging-and-Errors>

### Client

- ``IagonInsight``
- ``Network``
- ``IagonInsightError``

### Ledger JSON

- ``LedgerJSON``
