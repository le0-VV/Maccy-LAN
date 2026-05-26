# LAN Pasteboard Server V1

Maccy-LAN V1 adds an opt-in pasteboard receiver for trusted devices on the same local network.
It restores incoming payloads through the same pasteboard path Maccy uses for local history items,
so the protocol preserves every pasteboard type/value pair that Maccy stores.

## Release Scope

Included in V1:

- Disabled by default.
- Local-network TCP listener, default port `38755`.
- `GET /health` for readiness checks.
- `POST /pasteboard` for pasteboard writes.
- Shared-secret authentication with the `X-Maccy-LAN-Secret` header.
- Payload schema version `1`.
- Request timeout, header size limit, request body size limit, and payload validation.
- Preferences controls for enablement, port, generated secret, and server status.

Not included in V1:

- Device discovery.
- Pairing flow.
- Client-side sending from Maccy.
- Windows client.
- Transport encryption.

## Security Model

The V1 server is intended for trusted local networks only. It requires a non-empty shared secret
before it starts and rejects unauthenticated `POST /pasteboard` requests with `401 Unauthorized`.
Traffic is not encrypted in V1, so both the secret and pasteboard payload can be observed by a
network attacker. Do not enable it on public or untrusted networks.

## Enablement

Use Preferences -> Advanced -> LAN pasteboard server, or configure defaults:

```sh
defaults write org.p0deje.Maccy lanPasteboardSharedSecret "$(openssl rand -base64 32)"
defaults write org.p0deje.Maccy lanPasteboardServerPort 38755
defaults write org.p0deje.Maccy lanPasteboardServerEnabled -bool true
```

Disable it with:

```sh
defaults write org.p0deje.Maccy lanPasteboardServerEnabled -bool false
```

Maccy watches these defaults while running and restarts the listener when they change.

## API

### Health

```http
GET /health HTTP/1.1
Host: 127.0.0.1:38755
```

Success returns:

```http
HTTP/1.1 200 OK

OK
```

### Pasteboard Write

```http
POST /pasteboard HTTP/1.1
Host: 127.0.0.1:38755
X-Maccy-LAN-Secret: <shared-secret>
Content-Type: application/json
Content-Length: <bytes>

<payload>
```

Successful writes return `204 No Content`.

Example text payload:

```json
{
  "schemaVersion": 1,
  "contents": [
    {
      "type": "public.utf8-plain-text",
      "value": "aGVsbG8="
    }
  ],
  "title": "hello"
}
```

`value` is base64 because Swift `Data` is encoded as base64 in JSON.

Example request:

```sh
curl -i \
  -X POST "http://127.0.0.1:38755/pasteboard" \
  -H "X-Maccy-LAN-Secret: $MACCY_LAN_SECRET" \
  -H "Content-Type: application/json" \
  --data '{"schemaVersion":1,"contents":[{"type":"public.utf8-plain-text","value":"aGVsbG8="}],"title":"hello"}'
```

## Payload Schema

Top-level fields:

- `schemaVersion`: required integer. V1 supports `1`.
- `contents`: required non-empty array of pasteboard records.
- `application`: optional source bundle identifier or name.
- `title`: optional history title. If omitted or empty, Maccy generates one.
- `firstCopiedAt`: optional ISO-8601 date.
- `lastCopiedAt`: optional ISO-8601 date.

Content fields:

- `type`: required non-empty pasteboard type string.
- `value`: optional base64-encoded bytes.

## Response Codes

- `200 OK`: health check succeeded.
- `204 No Content`: pasteboard payload accepted.
- `400 Bad Request`: malformed HTTP, invalid JSON, unsupported schema, empty contents, empty type,
  invalid `Content-Length`, duplicate `Content-Length`, or size limit exceeded.
- `401 Unauthorized`: missing or incorrect shared secret.
- `404 Not Found`: unsupported `GET` or `POST` path.
- `405 Method Not Allowed`: unsupported HTTP method.

## Release Verification

Focused verification command:

```sh
xcodebuild test \
  -project Maccy.xcodeproj \
  -scheme Maccy \
  -destination 'platform=macOS,arch=arm64' \
  -only-testing:MaccyTests/LANPasteboardPayloadTests \
  CODE_SIGNING_ALLOWED=NO
```

The focused suite covers payload round trips, request parsing, startup rejection without a secret,
`GET /health`, unauthorized writes, invalid payload rejection, and successful authenticated writes
through a live TCP listener.
