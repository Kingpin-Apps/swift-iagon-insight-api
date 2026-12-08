#!/usr/bin/env python3
"""Build the bundled OpenAPI document from Iagon's published one.

    python3 scripts/fix-openapi.py [upstream.json] [output.json]

Defaults: ``scripts/upstream-openapi.json`` in, and
``Sources/SwiftIagonInsightAPI/openapi.json`` out. Python 3 stdlib only.
Running it again on the same input gives the same output.

Iagon publishes one document for three surfaces. Its schemas were inferred
from example responses, not written by hand, so the generated client needs
these fixes:

1. Only the native Insight API (``/v1``) is kept. The Blockfrost-compatible
   (``/api/v0``) and Koios-compatible (``/koios/v1``) surfaces are already
   served by SwiftBlockfrostAPI (``BlockfrostProvider.iagonInsight``) and
   SwiftKoios (``basePath``). Their example-inferred datum schemas are also
   deep enough to crash swift-openapi-generator, even when filtered out by
   tag.

2. Maps keyed by asset unit (``policy.assetName``), policy ID or metadata
   label were inferred as objects with one fixed property per key in the
   example. They become ``additionalProperties`` maps.

3. Free-form JSON (Plutus datums and redeemers, transaction metadata, native
   script JSON) was inferred as the one shape in the example. It points at
   ``LedgerJSON`` instead, overridden to the exact ``LedgerJSON`` enum in
   ``openapi-generator-config.yaml``. The datum schema alone, 21 levels deep,
   crashes the generator (SIGBUS).

4. Properties whose example value was ``null`` have an empty schema. The ones
   with an obvious type (hashes, epochs) get a nullable type. ``extended``
   and ``spent_by`` stay free-form.

5. Operation IDs lose their ``_v1`` segment (``get_v1_health`` becomes
   ``get_health``), so the generated methods read ``getHealth()``.

6. Error responses (4xx) have an example but no schema, so every error decodes
   as an untyped body. They point at a shared ``ErrorResponse`` schema
   (``{"success": false, "error": "..."}``).

The script fails loudly if a fix no longer finds its target, so a changed
upstream document shows up when it is refreshed.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_IN = ROOT / "scripts/upstream-openapi.json"
DEFAULT_OUT = ROOT / "Sources/SwiftIagonInsightAPI/openapi.json"

LEDGER_JSON = {"$ref": "#/components/schemas/LedgerJSON"}
ERROR_RESPONSE = {"$ref": "#/components/schemas/ErrorResponse"}

COMPONENT_SCHEMAS = {
    "LedgerJSON": {
        "description": (
            "Free-form JSON from the ledger (datum, redeemer, metadata, native "
            "script). Decoded as LedgerJSON, with numbers kept exact."
        ),
    },
    "ErrorResponse": {
        "type": "object",
        "description": "The body of every error response.",
        "properties": {
            "success": {"type": "boolean"},
            "error": {"type": "string", "description": "What went wrong."},
        },
    },
}

# Property name -> schema for properties whose example value was null.
NULL_EXAMPLE_TYPES = {
    "datum_hash": {"type": ["string", "null"]},
    "datum_type": {"type": ["string", "null"]},
    "script_hash": {"type": ["string", "null"]},
    "next_block": {"type": ["string", "null"]},
    "extra_entropy": {"type": ["string", "null"]},
    "dropped_epoch": {"type": ["integer", "null"]},
    "enacted_epoch": {"type": ["integer", "null"]},
    "expired_epoch": {"type": ["integer", "null"]},
    "ratified_epoch": {"type": ["integer", "null"]},
    "retiring_epoch": {"type": ["integer", "null"]},
}

# Free-form JSON, as (path, JSON pointer below the 200 response's `data`).
FREE_FORM = [
    ("/v1/datum/{datumHash}", ["properties", "value"]),
    ("/v1/txs/{txHash}/redeemers", ["items", "properties", "data"]),
    ("/v1/scripts/{scriptHash}/redeemers", ["items", "properties", "data"]),
    ("/v1/txs/{txHash}/metadata", ["items", "properties", "json_metadata"]),
    ("/v1/scripts/{scriptHash}/json", []),
]

# Keys that name a map entry rather than a field: an asset unit or policy ID
# (hex, optionally `policy.assetName`), or a metadata label (digits).
MAP_KEY = re.compile(r"^(?:[0-9a-f]{56}(?:\.[0-9a-f]*)?|[0-9]+)$")


def fail(message: str) -> None:
    sys.exit(f"fix-openapi: {message}")


def keep_v1(doc: dict) -> None:
    doc["paths"] = {k: v for k, v in doc["paths"].items() if k.startswith("/v1/")}
    if not doc["paths"]:
        fail("no /v1 paths found")


def success_data(doc: dict, path: str) -> dict:
    try:
        op = doc["paths"][path]["get"]
        schema = op["responses"]["200"]["content"]["application/json"]["schema"]
        return schema["properties"]["data"]
    except KeyError:
        fail(f"{path}: no 200 `data` schema")
        raise


def fix_free_form(doc: dict) -> int:
    count = 0
    for path, pointer in FREE_FORM:
        parent = success_data(doc, path)
        if not pointer:
            parent.clear()
            parent.update(LEDGER_JSON)
            count += 1
            continue
        for key in pointer[:-1]:
            if key not in parent:
                fail(f"{path}: {'/'.join(pointer)} not found")
            parent = parent[key]
        if pointer[-1] not in parent:
            fail(f"{path}: {'/'.join(pointer)} not found")
        parent[pointer[-1]] = dict(LEDGER_JSON)
        count += 1
    return count


def merge_value_schemas(values: list[dict]) -> dict:
    """One schema for every value of an inferred map, or free-form if they differ."""
    first = values[0]
    if all(v == first for v in values):
        return first
    if all(v.get("type") == "object" for v in values):
        properties: dict = {}
        for value in values:
            for name, schema in value.get("properties", {}).items():
                properties.setdefault(name, schema)
        return {"type": "object", "properties": properties}
    return {}


def fix_maps(node, count: list[int]) -> None:
    if isinstance(node, dict):
        props = node.get("properties")
        if isinstance(props, dict) and props and all(MAP_KEY.match(k) for k in props):
            values = list(props.values())
            del node["properties"]
            node["type"] = "object"
            node["additionalProperties"] = merge_value_schemas(values)
            count[0] += 1
        for value in node.values():
            fix_maps(value, count)
    elif isinstance(node, list):
        for value in node:
            fix_maps(value, count)


def fix_null_examples(node, count: list[int]) -> None:
    if isinstance(node, dict):
        props = node.get("properties")
        if isinstance(props, dict):
            for name, schema in props.items():
                if schema == {} and name in NULL_EXAMPLE_TYPES:
                    props[name] = dict(NULL_EXAMPLE_TYPES[name])
                    count[0] += 1
        for value in node.values():
            fix_null_examples(value, count)
    elif isinstance(node, list):
        for value in node:
            fix_null_examples(value, count)


def rename_operations(doc: dict) -> int:
    """`get_v1_blocks_latest` -> `get_blocks_latest`, so the method is `getBlocksLatest`."""
    seen: set[str] = set()
    for item in doc["paths"].values():
        for op in item.values():
            new = re.sub(r"^(get|post)_v1_", r"\1_", op["operationId"])
            if new in seen:
                fail(f"operationId {new} is not unique")
            seen.add(new)
            op["operationId"] = new
    return len(seen)


def fix_errors(doc: dict) -> int:
    count = 0
    for item in doc["paths"].values():
        for op in item.values():
            for status, response in op.get("responses", {}).items():
                if not status.startswith("4"):
                    continue
                content = response.setdefault("content", {})
                media = content.setdefault("application/json", {})
                if "schema" not in media:
                    media["schema"] = dict(ERROR_RESPONSE)
                    count += 1
    return count


def main() -> None:
    source = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_IN
    target = Path(sys.argv[2]) if len(sys.argv) > 2 else DEFAULT_OUT
    doc = json.loads(source.read_text())

    keep_v1(doc)
    rename_operations(doc)
    free_form = fix_free_form(doc)
    maps = [0]
    fix_maps(doc["paths"], maps)
    nulls = [0]
    fix_null_examples(doc["paths"], nulls)
    errors = fix_errors(doc)
    doc.setdefault("components", {}).setdefault("schemas", {}).update(COMPONENT_SCHEMAS)

    target.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
    print(
        f"{len(doc['paths'])} paths; {free_form} free-form JSON, {maps[0]} maps, "
        f"{nulls[0]} null-example types, {errors} error schemas -> {target.relative_to(ROOT)}"
    )


if __name__ == "__main__":
    main()
