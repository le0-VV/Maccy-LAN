---
id: "01KSF4DC6D44N7YV3F366T4SGJ"
title: "LAN pasteboard server requires a shared secret before accepting writes"
type: "decision"
status: "active"
tags:
  - "maccy-lan"
  - "pasteboard"
  - "server"
  - "auth"
  - "security"
created_at: "2026-05-25T08:35:51Z"
updated_at: "2026-05-25T08:35:51Z"
source:
  kind: "code"
  ref: "LAN pasteboard server hardening after subagent review"
evidence:
  -
    kind: "file"
    text: "Maccy/LANPasteboardServer.swift exposes secretHeaderName, requires the configured secret for POST /pasteboard, and sends 401 for missing or wrong secrets."
  -
    kind: "file"
    text: "Maccy/AppDelegate.swift starts the server with Defaults[.lanPasteboardSharedSecret]."
  -
    kind: "file"
    text: "Maccy/LANPasteboardPayload.swift validates schema version and non-empty content records before pasteboard writes."
  -
    kind: "test"
    text: "MaccyTests/LANPasteboardPayloadTests.swift covers header parsing, invalid Content-Length rejection, and payload validation failures."
confirm_public: true
supersedes:
  - "01KSF475X3T774VN3HP4FSR364"
content_hash: "sha256:391a80b12f0e1649bf34923d9bb4ef052f905b22c5905345e537fbbc7df3c4a0"
---
The LAN pasteboard server must remain opt-in and must not accept POST /pasteboard writes unless a non-empty lanPasteboardSharedSecret is configured. Clients send the secret in the X-Maccy-LAN-Secret header. GET /health does not require the secret. Payloads are still schemaVersion 1 JSON and are validated before Clipboard.shared.copy runs: unsupported schema versions, empty contents, and empty pasteboard type strings are rejected.
