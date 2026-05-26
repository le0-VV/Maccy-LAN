import Defaults
import Security
import SwiftUI

struct AdvancedSettingsPane: View {
  @Default(.lanPasteboardServerEnabled) private var lanPasteboardServerEnabled
  @Default(.lanPasteboardServerPort) private var lanPasteboardServerPort
  @Default(.lanPasteboardSharedSecret) private var lanPasteboardSharedSecret

  @State private var lanPasteboardServerState = LANPasteboardServer.shared.currentState()

  private let portFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.minimum = 1
    formatter.maximum = 65_535
    return formatter
  }()

  var body: some View {
    VStack(alignment: .leading) {
      Defaults.Toggle(key: .ignoreEvents) {
        Text("TurnOff", tableName: "AdvancedSettings")
      }
      Text("TurnOffDescription", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
      Text("TurnOffShellScript", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .font(.system(size: 11, design: .monospaced))
        .controlSize(.small)
        .padding(.vertical, 2)
      Text("TurnOffViaMenuIconDescription", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
      Text("TurnOffNextShellScript", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .font(.system(size: 11, design: .monospaced))
        .controlSize(.small)
        .padding(.vertical, 2)

      Divider()

      Defaults.Toggle(key: .clearOnQuit) {
        Text("ClearHistoryOnQuit", tableName: "AdvancedSettings")
      }.help(Text("ClearHistoryOnQuitTooltip", tableName: "AdvancedSettings"))

      Defaults.Toggle(key: .clearSystemClipboard) {
        Text("ClearSystemClipboard", tableName: "AdvancedSettings")
      }.help(Text("ClearSystemClipboardTooltip", tableName: "AdvancedSettings"))

      Divider()

      Toggle(isOn: $lanPasteboardServerEnabled) {
        Text(Self.localized("LANPasteboardServer", fallback: "LAN pasteboard server"))
      }

      Text(lanPasteboardServerStatus)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(lanPasteboardServerStatusColor)
        .controlSize(.small)

      HStack {
        Text(Self.localized("LANPasteboardServerPort", fallback: "Port:"))
          .frame(width: 54, alignment: .trailing)
        TextField("", value: lanPasteboardServerPortBinding, formatter: portFormatter)
          .frame(width: 80)
        Stepper("", value: lanPasteboardServerPortBinding, in: 1...65_535)
          .labelsHidden()
      }

      HStack {
        Text(Self.localized("LANPasteboardServerSecret", fallback: "Secret:"))
          .frame(width: 54, alignment: .trailing)
        SecureField("", text: $lanPasteboardSharedSecret)
          .frame(width: 230)
        Button(Self.localized("LANPasteboardServerGenerateSecret", fallback: "Generate")) {
          generateLANPasteboardSharedSecret()
        }
      }

      Text(
        Self.localized(
          "LANPasteboardServerSecurityWarning",
          fallback: "Use only on trusted local networks. " +
            "V1 authenticates writes with the shared secret, but does not encrypt traffic."
        )
      )
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
    }
    .frame(minWidth: 350, maxWidth: 450)
    .padding()
    .task {
      await refreshLANPasteboardServerState()
    }
  }

  private var lanPasteboardServerPortBinding: Binding<Int> {
    Binding(
      get: { lanPasteboardServerPort },
      set: { lanPasteboardServerPort = max(1, min(65_535, $0)) }
    )
  }

  private var lanPasteboardServerStatus: String {
    guard lanPasteboardServerEnabled else {
      return Self.localized("LANPasteboardServerStopped", fallback: "Stopped.")
    }

    guard !lanPasteboardSharedSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return Self.localized(
        "LANPasteboardServerSecretRequired",
        fallback: "Secret required before the server can start."
      )
    }

    switch lanPasteboardServerState {
    case .stopped:
      return Self.localized("LANPasteboardServerWaiting", fallback: "Waiting for server to start.")
    case .starting(let port):
      return String(
        format: Self.localized("LANPasteboardServerStarting", fallback: "Starting on port %@."),
        "\(port)"
      )
    case .running(let port):
      return String(
        format: Self.localized("LANPasteboardServerRunning", fallback: "Listening on port %@."),
        "\(port)"
      )
    case .failed(_, let reason):
      return String(
        format: Self.localized("LANPasteboardServerFailed", fallback: "Unable to start: %@."),
        reason
      )
    }
  }

  private var lanPasteboardServerStatusColor: Color {
    if !lanPasteboardServerEnabled {
      return .gray
    }

    if lanPasteboardSharedSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return .orange
    }

    switch lanPasteboardServerState {
    case .running:
      return .green
    case .failed:
      return .red
    case .starting:
      return .orange
    case .stopped:
      return .gray
    }
  }

  private func generateLANPasteboardSharedSecret() {
    var bytes = [UInt8](repeating: 0, count: 32)
    let status = bytes.withUnsafeMutableBytes { buffer -> OSStatus in
      guard let baseAddress = buffer.baseAddress else {
        return errSecParam
      }
      return SecRandomCopyBytes(kSecRandomDefault, buffer.count, baseAddress)
    }

    if status == errSecSuccess {
      lanPasteboardSharedSecret = Data(bytes).base64EncodedString()
    } else {
      lanPasteboardSharedSecret = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    }
  }

  @MainActor
  private func refreshLANPasteboardServerState() async {
    while !Task.isCancelled {
      lanPasteboardServerState = LANPasteboardServer.shared.currentState()
      try? await Task.sleep(nanoseconds: 500_000_000)
    }
  }

  private static func localized(_ key: String, fallback: String) -> String {
    NSLocalizedString(key, tableName: "AdvancedSettings", bundle: .main, value: fallback, comment: "")
  }
}

#Preview {
  AdvancedSettingsPane()
    .environment(\.locale, .init(identifier: "en"))
}
