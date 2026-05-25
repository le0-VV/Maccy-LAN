import Foundation

enum LANPasteboardPayloadValidationError: Error {
  case unsupportedSchemaVersion
  case emptyContents
  case emptyContentType
}

struct LANPasteboardPayload: Codable, Equatable {
  static let supportedSchemaVersion = 1

  struct Content: Codable, Equatable {
    var type: String
    var value: Data?

    init(type: String, value: Data?) {
      self.type = type
      self.value = value
    }

    init(_ content: HistoryItemContent) {
      type = content.type
      value = content.value
    }

    func historyItemContent() -> HistoryItemContent {
      HistoryItemContent(type: type, value: value)
    }
  }

  var schemaVersion: Int
  var contents: [Content]
  var application: String?
  var title: String?
  var firstCopiedAt: Date?
  var lastCopiedAt: Date?

  init(
    schemaVersion: Int = 1,
    contents: [Content],
    application: String? = nil,
    title: String? = nil,
    firstCopiedAt: Date? = nil,
    lastCopiedAt: Date? = nil
  ) {
    self.schemaVersion = schemaVersion
    self.contents = contents
    self.application = application
    self.title = title
    self.firstCopiedAt = firstCopiedAt
    self.lastCopiedAt = lastCopiedAt
  }

  init(_ item: HistoryItem) {
    schemaVersion = Self.supportedSchemaVersion
    contents = item.contents.map(Content.init)
    application = item.application
    title = item.title
    firstCopiedAt = item.firstCopiedAt
    lastCopiedAt = item.lastCopiedAt
  }

  func validate() throws {
    guard schemaVersion == Self.supportedSchemaVersion else {
      throw LANPasteboardPayloadValidationError.unsupportedSchemaVersion
    }
    guard !contents.isEmpty else {
      throw LANPasteboardPayloadValidationError.emptyContents
    }
    guard contents.allSatisfy({ !$0.type.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
      throw LANPasteboardPayloadValidationError.emptyContentType
    }
  }

  func validatedHistoryItem() throws -> HistoryItem {
    try validate()
    return historyItem()
  }

  func historyItem() -> HistoryItem {
    let item = HistoryItem(contents: contents.map { $0.historyItemContent() })
    item.application = application
    if let firstCopiedAt {
      item.firstCopiedAt = firstCopiedAt
    }
    if let lastCopiedAt {
      item.lastCopiedAt = lastCopiedAt
    }
    item.title = title?.isEmpty == false ? title ?? "" : item.generateTitle()
    return item
  }
}
