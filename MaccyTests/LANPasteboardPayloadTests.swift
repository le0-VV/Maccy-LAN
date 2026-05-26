import AppKit
import XCTest
@testable import Maccy

final class LANPasteboardPayloadTests: XCTestCase {
  func testPayloadRoundTripPreservesTypesAndData() {
    let textData = "hello".data(using: .utf8)!
    let item = HistoryItem(contents: [
      HistoryItemContent(type: NSPasteboard.PasteboardType.string.rawValue, value: textData),
      HistoryItemContent(type: NSPasteboard.PasteboardType.png.rawValue, value: Data([0, 1, 2]))
    ])
    item.application = "org.example.Source"
    item.title = item.generateTitle()

    let payload = LANPasteboardPayload(item)
    let decoded = payload.historyItem()

    XCTAssertEqual(decoded.application, "org.example.Source")
    XCTAssertEqual(decoded.contents.map(\.type), item.contents.map(\.type))
    XCTAssertEqual(decoded.contents.map(\.value), item.contents.map(\.value))
  }

  func testServerRequestParsesHttpBody() {
    let body = #"{"contents":[]}"#
    let request = LANPasteboardServerRequest(data: Data("""
    POST /pasteboard HTTP/1.1\r
    Host: localhost\r
    \(LANPasteboardServer.secretHeaderName): test-secret\r
    Content-Length: \(body.utf8.count)\r
    \r
    \(body)
    """.utf8))

    XCTAssertEqual(request?.method, "POST")
    XCTAssertEqual(request?.path, "/pasteboard")
    XCTAssertEqual(request?.header(named: LANPasteboardServer.secretHeaderName), "test-secret")
    XCTAssertEqual(String(data: request?.body ?? Data(), encoding: .utf8), body)
  }

  func testServerRequestRejectsInvalidContentLength() {
    let request = LANPasteboardServerRequest(data: Data("""
    POST /pasteboard HTTP/1.1\r
    Host: localhost\r
    Content-Length: nope\r
    \r
    {}
    """.utf8))

    XCTAssertNil(request)
  }

  func testServerRequestRejectsDuplicateContentLength() {
    let request = LANPasteboardServerRequest(data: Data("""
    POST /pasteboard HTTP/1.1\r
    Host: localhost\r
    Content-Length: 2\r
    Content-Length: 2\r
    \r
    {}
    """.utf8))

    XCTAssertNil(request)
  }

  func testPayloadValidationRejectsUnsupportedSchemaVersion() {
    let payload = LANPasteboardPayload(schemaVersion: 2, contents: [
      LANPasteboardPayload.Content(type: NSPasteboard.PasteboardType.string.rawValue, value: Data("hello".utf8))
    ])

    XCTAssertThrowsError(try payload.validatedHistoryItem())
  }

  func testPayloadValidationRejectsEmptyContents() {
    let payload = LANPasteboardPayload(contents: [])

    XCTAssertThrowsError(try payload.validatedHistoryItem())
  }

  func testPayloadValidationRejectsEmptyContentType() {
    let payload = LANPasteboardPayload(contents: [
      LANPasteboardPayload.Content(type: " ", value: Data("hello".utf8))
    ])

    XCTAssertThrowsError(try payload.validatedHistoryItem())
  }

  func testServerRejectsStartupWithoutSharedSecret() async throws {
    let server = LANPasteboardServer()
    server.start(port: 0, sharedSecret: " ")
    defer { server.stop() }

    let state = try await waitForTerminalState(server)
    switch state {
    case .failed(_, let reason):
      XCTAssertTrue(reason.contains("shared secret"))
    default:
      XCTFail("Expected failed state, got \(state)")
    }
  }

  func testServerRoutesRequestsOverTCP() async throws {
    let receivedPasteboard = expectation(description: "received pasteboard payload")
    let lock = NSLock()
    var receivedItem: HistoryItem?

    let server = LANPasteboardServer { item in
      lock.lock()
      receivedItem = item
      lock.unlock()
      receivedPasteboard.fulfill()
    }
    let port = try await startServer(server, sharedSecret: "test-secret")
    defer { server.stop() }

    let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)"))
    let (healthData, healthResponse) = try await URLSession.shared.data(from: baseURL.appending(path: "health"))
    XCTAssertEqual((healthResponse as? HTTPURLResponse)?.statusCode, 200)
    XCTAssertEqual(String(data: healthData, encoding: .utf8), "OK")

    let payloadData = try makePayloadData(text: "hello from lan")
    let (unauthorizedStatus, _) = try await post(
      to: baseURL.appending(path: "pasteboard"),
      body: payloadData
    )
    XCTAssertEqual(unauthorizedStatus, 401)

    let (badRequestStatus, _) = try await post(
      to: baseURL.appending(path: "pasteboard"),
      sharedSecret: "test-secret",
      body: Data(#"{"schemaVersion":1,"contents":[]}"#.utf8)
    )
    XCTAssertEqual(badRequestStatus, 400)

    let (acceptedStatus, _) = try await post(
      to: baseURL.appending(path: "pasteboard"),
      sharedSecret: "test-secret",
      body: payloadData
    )
    XCTAssertEqual(acceptedStatus, 204)
    await fulfillment(of: [receivedPasteboard], timeout: 2)

    lock.lock()
    let item = receivedItem
    lock.unlock()
    XCTAssertEqual(item?.title, "hello from lan")
    XCTAssertEqual(item?.contents.first?.type, NSPasteboard.PasteboardType.string.rawValue)
    XCTAssertEqual(item?.contents.first?.value, Data("hello from lan".utf8))
  }

  private enum TestError: Error {
    case serverFailed(String)
    case timeout
    case missingHTTPResponse
  }

  private func startServer(_ server: LANPasteboardServer, sharedSecret: String) async throws -> UInt16 {
    server.start(port: 0, sharedSecret: sharedSecret)

    let deadline = Date().addingTimeInterval(5)
    while Date() < deadline {
      switch server.currentState() {
      case .running(let port):
        return port
      case .failed(_, let reason):
        throw TestError.serverFailed(reason)
      case .stopped, .starting:
        try await Task.sleep(nanoseconds: 50_000_000)
      }
    }

    throw TestError.timeout
  }

  private func waitForTerminalState(_ server: LANPasteboardServer) async throws -> LANPasteboardServer.State {
    let deadline = Date().addingTimeInterval(5)
    while Date() < deadline {
      let state = server.currentState()
      switch state {
      case .failed, .running:
        return state
      case .stopped, .starting:
        try await Task.sleep(nanoseconds: 50_000_000)
      }
    }

    throw TestError.timeout
  }

  private func makePayloadData(text: String) throws -> Data {
    let payload = LANPasteboardPayload(
      contents: [
        LANPasteboardPayload.Content(
          type: NSPasteboard.PasteboardType.string.rawValue,
          value: Data(text.utf8)
        )
      ],
      title: text
    )
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(payload)
  }

  private func post(to url: URL, sharedSecret: String? = nil, body: Data) async throws -> (Int, Data) {
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.httpBody = body
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let sharedSecret {
      request.setValue(sharedSecret, forHTTPHeaderField: LANPasteboardServer.secretHeaderName)
    }

    let (data, response) = try await URLSession.shared.data(for: request)
    guard let httpResponse = response as? HTTPURLResponse else {
      throw TestError.missingHTTPResponse
    }
    return (httpResponse.statusCode, data)
  }
}
