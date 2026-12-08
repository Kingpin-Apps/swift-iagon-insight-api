# Paging and Errors

Read long lists page by page, and handle the statuses Iagon answers with.

## Overview

### Paging

List routes take `limit` (1 to 100, default 20) and `offset` (0 to 100,000). Some also take
`order` (`asc` or `desc`; newest first by default). The response has a `pagination` object with
`limit`, `offset`, `total` and `hasMore`:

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

### Errors

Every operation returns an `Output` enum with one case per documented status. Use `.ok` to get
the success body. If the response has another status, `.ok` throws, and the error includes that
status. To handle a status yourself, switch on the output:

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

Every 4xx body decodes as `ErrorResponse`, with `success: false` and an `error` message.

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

### Live Tests

The package's live tests only read; they never submit a transaction. They run only with
`IAGON_LIVE_TESTS=1` and a key, and `op run` gets the key from 1Password for that command only:

```bash
op run --env-file ~/.secrets.env -- env IAGON_LIVE_TESTS=1 swift test --filter Live
```
