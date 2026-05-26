import Foundation
import Logging
import Network

final class LANPasteboardServer {
  static let shared = LANPasteboardServer()

  typealias PasteboardWriter = (HistoryItem) -> Void

  enum State: Equatable {
    case stopped
    case starting(port: UInt16)
    case running(port: UInt16)
    case failed(port: UInt16?, reason: String)
  }

  private enum Response {
    static let ok = "HTTP/1.1 204 No Content\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    static let health = [
      "HTTP/1.1 200 OK",
      "Content-Type: text/plain",
      "Content-Length: 2",
      "Connection: close",
      "",
      "OK"
    ].joined(separator: "\r\n")
    static let badRequest = "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    static let unauthorized = "HTTP/1.1 401 Unauthorized\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    static let notFound = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    static let methodNotAllowed = "HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
  }

  static let secretHeaderName = "X-Maccy-LAN-Secret"

  private let logger = Logger(label: "org.p0deje.Maccy.LANPasteboardServer")
  private let queue = DispatchQueue(label: "org.p0deje.Maccy.LANPasteboardServer")
  private let decoder = JSONDecoder()
  private let pasteboardWriter: PasteboardWriter
  private let maxHeaderSize = 64 * 1024
  private let maxRequestSize = 128 * 1024 * 1024
  private let requestTimeout: DispatchTimeInterval = .seconds(30)
  private var listener: NWListener?
  private var sharedSecret = ""
  private var state = State.stopped

  init(pasteboardWriter: @escaping PasteboardWriter = { item in
    Task { @MainActor in
      Clipboard.shared.copy(item)
    }
  }) {
    self.pasteboardWriter = pasteboardWriter
    decoder.dateDecodingStrategy = .iso8601
  }

  func start(port: UInt16 = 38755, sharedSecret: String) {
    let normalizedSecret = sharedSecret.trimmingCharacters(in: .whitespacesAndNewlines)

    queue.async { [weak self] in
      self?.startOnQueue(port: port, sharedSecret: normalizedSecret)
    }
  }

  func stop() {
    queue.async { [weak self] in
      self?.stopOnQueue()
    }
  }

  func currentState() -> State {
    queue.sync {
      state
    }
  }

  private func startOnQueue(port: UInt16, sharedSecret: String) {
    stopOnQueue()

    guard !sharedSecret.isEmpty else {
      let reason = "shared secret is not configured"
      logger.warning("Unable to start LAN pasteboard server: \(reason)")
      state = .failed(port: port, reason: reason)
      return
    }

    guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
      let reason = "invalid port \(port)"
      logger.error("Unable to start LAN pasteboard server: \(reason)")
      state = .failed(port: port, reason: reason)
      return
    }

    state = .starting(port: port)

    do {
      let listener = try NWListener(using: .tcp, on: endpointPort)
      listener.newConnectionHandler = { [weak self] connection in
        self?.handle(connection)
      }
      listener.stateUpdateHandler = { [weak self, weak listener] state in
        guard let self else { return }

        switch state {
        case .ready:
          let activePort = listener?.port?.rawValue ?? port
          self.logger.info("LAN pasteboard server listening on port \(activePort)")
          self.state = .running(port: activePort)
        case .failed(let error):
          let activePort = listener?.port?.rawValue ?? port
          self.logger.error("LAN pasteboard server failed on port \(activePort): \(error.localizedDescription)")
          self.stopOnQueue(
            matching: listener,
            nextState: .failed(port: activePort, reason: error.localizedDescription)
          )
        case .cancelled:
          self.stopOnQueue(matching: listener)
        default:
          break
        }
      }
      self.listener = listener
      self.sharedSecret = sharedSecret
      listener.start(queue: queue)
    } catch {
      logger.error("Unable to start LAN pasteboard server: \(error.localizedDescription)")
      state = .failed(port: port, reason: error.localizedDescription)
    }
  }

  private func stopOnQueue(matching expectedListener: NWListener? = nil, nextState: State = .stopped) {
    if let expectedListener, listener !== expectedListener {
      return
    }

    listener?.cancel()
    listener = nil
    sharedSecret = ""
    state = nextState
  }

  private func handle(_ connection: NWConnection) {
    connection.start(queue: queue)
    queue.asyncAfter(deadline: .now() + requestTimeout) { [weak connection] in
      connection?.cancel()
    }
    receiveRequest(on: connection)
  }

  private func receiveRequest(on connection: NWConnection, buffer: Data = Data()) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, _ in
      guard let self, let data, !data.isEmpty else {
        self?.send(Response.badRequest, on: connection)
        return
      }

      let requestData = buffer + data
      if requestData.range(of: Data("\r\n\r\n".utf8)) == nil, requestData.count > self.maxHeaderSize {
        self.send(Response.badRequest, on: connection)
        return
      }

      guard requestData.count <= self.maxRequestSize else {
        self.send(Response.badRequest, on: connection)
        return
      }

      if LANPasteboardServerRequest.isComplete(requestData) {
        self.route(requestData, connection: connection)
      } else if isComplete {
        self.send(Response.badRequest, on: connection)
      } else {
        self.receiveRequest(on: connection, buffer: requestData)
      }
    }
  }

  private func route(_ data: Data, connection: NWConnection) {
    guard let request = LANPasteboardServerRequest(data: data) else {
      send(Response.badRequest, on: connection)
      return
    }

    switch (request.method, request.path) {
    case ("GET", "/health"):
      send(Response.health, on: connection)
    case ("POST", "/pasteboard"):
      guard request.header(named: Self.secretHeaderName) == sharedSecret else {
        send(Response.unauthorized, on: connection)
        return
      }
      receivePasteboard(request.body, connection: connection)
    case ("GET", _), ("POST", _):
      send(Response.notFound, on: connection)
    default:
      send(Response.methodNotAllowed, on: connection)
    }
  }

  private func receivePasteboard(_ body: Data, connection: NWConnection) {
    do {
      let payload = try decoder.decode(LANPasteboardPayload.self, from: body)
      try payload.validate()
      pasteboardWriter(payload.historyItem())
      send(Response.ok, on: connection)
    } catch {
      send(Response.badRequest, on: connection)
    }
  }

  private func send(_ response: String, on connection: NWConnection) {
    connection.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in
      connection.cancel()
    })
  }
}

struct LANPasteboardServerRequest {
  var method: String
  var path: String
  var headers: [String: [String]]
  var body: Data

  func header(named name: String) -> String? {
    headers[name.lowercased()]?.last
  }

  static func isComplete(_ data: Data) -> Bool {
    guard let headers = parseHeaders(data) else {
      return false
    }

    guard let contentLength = headers.contentLength else {
      return true
    }

    return data[headers.bodyStart...].count >= contentLength
  }

  init?(data: Data) {
    guard let headers = Self.parseHeaders(data) else {
      return nil
    }

    guard let contentLength = headers.contentLength else {
      body = Data(data[headers.bodyStart...])
      method = headers.method
      path = headers.path
      self.headers = headers.headers
      return
    }

    let rawBody = data[headers.bodyStart...]
    guard rawBody.count >= contentLength else {
      return nil
    }

    body = Data(rawBody.prefix(contentLength))
    method = headers.method
    path = headers.path
    self.headers = headers.headers
  }

  private static func parseHeaders(_ data: Data) -> (
    method: String,
    path: String,
    headers: [String: [String]],
    bodyStart: Data.Index,
    contentLength: Int?
  )? {
    guard let delimiter = data.range(of: Data("\r\n\r\n".utf8)) else {
      return nil
    }

    let headerData = data[..<delimiter.lowerBound]
    guard let headerText = String(data: headerData, encoding: .utf8) else {
      return nil
    }

    let headerLines = headerText.components(separatedBy: "\r\n")
    let requestLine = headerLines.first
    let parts = requestLine?.split(separator: " ", maxSplits: 2).map(String.init)
    guard let parts, parts.count >= 2 else {
      return nil
    }

    var headers: [String: [String]] = [:]
    for line in headerLines.dropFirst() {
      guard let separator = line.firstIndex(of: ":") else {
        return nil
      }

      let name = line[..<separator].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty else {
        return nil
      }
      headers[name, default: []].append(value)
    }

    let contentLength: Int?
    let contentLengthHeaders = headers["content-length"] ?? []
    switch contentLengthHeaders.count {
    case 0:
      contentLength = nil
    case 1:
      guard let parsedContentLength = Int(contentLengthHeaders[0]), parsedContentLength >= 0 else {
        return nil
      }
      contentLength = parsedContentLength
    default:
      return nil
    }

    return (
      method: parts[0].uppercased(),
      path: parts[1],
      headers: headers,
      bodyStart: delimiter.upperBound,
      contentLength: contentLength
    )
  }
}
