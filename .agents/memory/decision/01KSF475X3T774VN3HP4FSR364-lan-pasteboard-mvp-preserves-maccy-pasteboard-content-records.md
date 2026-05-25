---
id: "01KSF475X3T774VN3HP4FSR364"
title: "LAN pasteboard MVP preserves Maccy pasteboard content records"
type: "decision"
status: "active"
tags:
  - "maccy-lan"
  - "pasteboard"
  - "server"
  - "payload"
  - "mvp"
created_at: "2026-05-25T08:32:28Z"
updated_at: "2026-05-25T08:32:28Z"
source:
  kind: "code"
  ref: "Maccy/LANPasteboardPayload.swift and Maccy/LANPasteboardServer.swift implementation"
evidence:
  -
    kind: "file"
    text: "Maccy/LANPasteboardPayload.swift defines schemaVersion, contents, and HistoryItem conversion."
  -
    kind: "file"
    text: "Maccy/LANPasteboardServer.swift routes GET /health and POST /pasteboard and restores payloads via Clipboard.shared.copy."
  -
    kind: "file"
    text: "Maccy/Extensions/Defaults.Keys+Names.swift keeps lanPasteboardServerEnabled default false and lanPasteboardServerPort default 38755."
confirm_public: true
content_hash: "sha256:0380840183557362bf600d0477ee1a39d0e7b57182a8f58426e96d5a71d8e0ad"
---
The LAN pasteboard MVP uses a schemaVersion 1 JSON payload with a contents array that preserves arbitrary pasteboard type strings and optional Data bytes. Incoming payloads are converted back into HistoryItem values and restored through Clipboard.shared.copy on the main actor. The server uses NWListener with GET /health and POST /pasteboard, is disabled by default with lanPasteboardServerEnabled false, and defaults to port 38755. There is no auth, pairing, client, or discovery yet, so keep the server opt-in and treat LAN exposure as not production-secure until pairing and authentication are designed.
