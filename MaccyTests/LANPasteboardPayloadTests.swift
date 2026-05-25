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
}
