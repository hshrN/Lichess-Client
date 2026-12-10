# Player records in NDJSON responses

The following and online-bot list endpoints return one JSON player record per line. Refresh skips invalid records. Do not synthesize a player when a record is truncated, is not an object, or contains no usable identifier. Prefer the supplied ID; if only a display handle is supplied, retain its casing for display and lowercase it for stable identity across refreshes.

This change does not alter event/game streaming, transport chunk framing, reconnect policy or move handling. The live streams use Foundation’s async line sequence: a network chunk is not a JSON record.

**Offline regression suite:** `LichessPlayerRecordTests` in the Lichess Board Tests target covers empty/whitespace, truncated, array and missing-identity records, name-only stable IDs, and ID-only records. Run the test class on an iOS simulator; no account, API credentials, or live games are needed. Linux preparation did not execute XCTest.
