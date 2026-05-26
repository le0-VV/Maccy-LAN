---
id: "01KSHE028AA6V9SR2ETKQJ5KBT"
title: "LAN pasteboard server V1 release point is tagged locally"
type: "decision"
status: "active"
tags:
  - "maccy-lan"
  - "pasteboard"
  - "server"
  - "release"
  - "v1"
created_at: "2026-05-26T06:01:50Z"
updated_at: "2026-05-26T06:01:50Z"
source:
  kind: "code"
  ref: "commit 9576c46 and tag lan-pasteboard-server-v1"
evidence:
  -
    kind: "git"
    text: "git log --oneline --decorate -3 shows 9576c46 (HEAD -> codex-lan-pasteboard-server-v1, tag: lan-pasteboard-server-v1) feat(lan): prepare pasteboard server v1 release."
  -
    kind: "test"
    text: "xcodebuild test -project Maccy.xcodeproj -scheme Maccy -destination 'platform=macOS,arch=arm64' -only-testing:MaccyTests/LANPasteboardPayloadTests CODE_SIGNING_ALLOWED=NO passed with 9 tests and 0 failures."
  -
    kind: "build"
    text: "xcodebuild build -project Maccy.xcodeproj -scheme Maccy -configuration Release -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO succeeded."
  -
    kind: "environment"
    text: "security find-identity -v -p codesigning reported 0 valid identities, so signed/notarized distribution was not created in this environment."
content_hash: "sha256:490e6945ba197feb206d5b62e2d4fdb239727b4bffaa259001c3a609be249e04"
---
The server-only LAN pasteboard V1 release point is commit 9576c46 on branch codex-lan-pasteboard-server-v1 and annotated tag lan-pasteboard-server-v1. V1 remains receiver/server scoped: opt-in local-network listener, default port 38755, GET /health, authenticated POST /pasteboard with X-Maccy-LAN-Secret, payload schema version 1, settings controls, and trusted-LAN/plaintext security documentation. Client-side sending, discovery, pairing, Windows client support, and transport encryption remain outside V1. Focused LAN tests and a signing-disabled Release build passed on May 26, 2026. A signed/notarized public macOS distribution still requires an Apple code-signing identity or updated release signing configuration.
