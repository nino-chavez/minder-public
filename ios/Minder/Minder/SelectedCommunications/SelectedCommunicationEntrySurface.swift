import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// Three explicit entry points. There is intentionally no inbox list, mailbox
/// search, thread history, call history, or background file enumeration here.
struct SelectedCommunicationEntrySurface: View {
    @Bindable var runtime: SelectedCommunicationRuntime
    var onReadyForReview: () -> Void
    @State private var fileImporter = false

    var body: some View {
        Menu("Add selected item", systemImage: "plus") {
            Button("Paste text") {
#if canImport(UIKit)
                if let text = UIPasteboard.general.string, !text.isEmpty { runtime.receivePastedText(text); onReadyForReview() }
#endif
            }
            Button("Import text file") { fileImporter = true }
        }
        .fileImporter(isPresented: $fileImporter, allowedContentTypes: [.plainText, .utf8PlainText, .text]) { result in
            guard case let .success(url) = result, url.startAccessingSecurityScopedResource() else { return }
            defer { url.stopAccessingSecurityScopedResource() }
            guard let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty else { return }
            runtime.receiveUserSelectedFileText(text, fileName: url.lastPathComponent)
            onReadyForReview()
        }
        .accessibilityIdentifier("selected-communication-explicit-entry")
    }
}
