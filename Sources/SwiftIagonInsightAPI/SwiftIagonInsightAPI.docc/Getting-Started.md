# Getting Started

Add the package, give it a key, and make your first requests.

## Overview

### Add the Package

```swift
.package(url: "https://github.com/Kingpin-Apps/swift-iagon-insight-api.git", from: "0.2.0"),
```

```swift
.product(name: "SwiftIagonInsightAPI", package: "swift-iagon-insight-api"),
```

The package needs Swift 6.0 or later, on iOS 14, macOS 13, watchOS 7 or tvOS 14.

### Give It a Key

Every request sends the key as `Authorization: Bearer <key>`. One key works on mainnet,
preprod and preview.

``IagonInsight/init(network:apiKey:basePath:environmentVariable:client:)`` takes the key from
`apiKey`. If you leave it out, it reads `IAGON_API_KEY`. Pass `environmentVariable:` to read a
different variable, or `nil` to turn the lookup off. If no key is found, the initialiser throws
``IagonInsightError/missingAPIKey(_:)`` before it sends a request.

```swift
let mainnet = try IagonInsight(network: .mainnet)
let preprod = try IagonInsight(network: .preprod, apiKey: "your-key")
```

To use another server, pass `basePath:`. A malformed URL throws
``IagonInsightError/invalidBasePath(_:)``.

### Make Requests

Every operation is a method on ``IagonInsight/client``. Its name comes from the route,
without the `/v1` prefix: `GET /v1/utxos/address/{address}` is `getUtxosAddressAddress`.

```swift
let page = try await mainnet.client.getUtxosAddressAddress(
    path: .init(address: "addr1..."),
    query: .init(limit: 100, offset: 0)
).ok.body.json

let sent = try await preprod.client.postTxSubmit(body: .json(.init(tx: signedCBORHex))).ok.body.json
print(sent.data?.txHash ?? "")
```

### Operation Groups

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

### What Iagon Does Not Serve

- One governance proposal by id, votes per proposal, or the constitutional committee. Votes
  are listed per DRep and per pool only.
- A whole DRep or pool stake distribution. Stake is served one DRep or one pool at a time.
- An anchor hash on the DRep route (only the URL).
- KES period information.

The schemas were inferred from Iagon's example responses. A field whose example was missing or
`null` can have a type that is wrong in some responses. The live tests check the busiest routes
against real mainnet data. Other routes have not been checked against live data.
