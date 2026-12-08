# ``SwiftIagonInsightAPI``

A Swift client for Iagon's native Insight Cardano API.

## Overview

Create an ``IagonInsight`` client for a ``Network`` and call any generated operation on its `client`:

```swift
let api = try IagonInsight(network: .mainnet)
let tip = try await api.client.getBlocksLatest().ok.body.json
```

The API key is sent as a bearer token. It comes from the `apiKey` argument or the `IAGON_API_KEY` environment variable.

Free-form ledger JSON (datums, redeemers, metadata, native scripts) decodes as ``LedgerJSON``, which keeps numbers exact.

## Topics

### Client

- ``IagonInsight``
- ``Network``
- ``IagonInsightError``

### Ledger JSON

- ``LedgerJSON``
