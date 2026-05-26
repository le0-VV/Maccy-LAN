# LAN Pasteboard Server V1 Release Notes

## Summary

This release introduces the first supported LAN pasteboard receiver for Maccy-LAN. The server is
disabled by default and can receive authenticated pasteboard payloads from trusted devices on the
same local network.

## Highlights

- Preserves arbitrary Maccy pasteboard content records by carrying pasteboard type strings and
  base64-encoded data bytes.
- Adds a local-network TCP listener with `GET /health` and `POST /pasteboard`.
- Requires a non-empty shared secret and the `X-Maccy-LAN-Secret` header for pasteboard writes.
- Adds Preferences -> Advanced controls for enabling the server, choosing the port, generating the
  secret, and checking listener status.
- Adds live TCP test coverage for health, authorization, invalid payloads, and successful writes.

## Known Limitations

- Trusted LAN only. V1 authenticates writes but does not encrypt traffic.
- Maccy-LAN can receive payloads, but client-side sending is not part of this release.
- Discovery, pairing, and Windows client support are not part of this release.

## Verification

Validated on May 26, 2026 with:

```sh
xcodebuild test \
  -project Maccy.xcodeproj \
  -scheme Maccy \
  -destination 'platform=macOS,arch=arm64' \
  -only-testing:MaccyTests/LANPasteboardPayloadTests \
  CODE_SIGNING_ALLOWED=NO
```

Result: 9 tests, 0 failures.

```sh
xcodebuild build \
  -project Maccy.xcodeproj \
  -scheme Maccy \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  CODE_SIGNING_ALLOWED=NO
```

Result: build succeeded.

Signed/notarized distribution still requires a local Apple signing identity for team `MN3X4648SC`
or an updated release signing configuration.
