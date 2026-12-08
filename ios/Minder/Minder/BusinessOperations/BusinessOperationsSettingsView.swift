import SwiftUI
import StoreKit

/// The purchase and support boundary is deliberately small: it says what is
/// configured, offers a verified refresh/restore, and exports only a
/// content-free local receipt after a person explicitly taps Share.
struct BusinessOperationsSettingsView: View {
    @ObservedObject var runtime: MinderBusinessOperationsRuntime
    @State private var diagnosticURL: URL?
    @State private var diagnosticError: String?

    var body: some View {
        Group {
            if hasConfiguredProducts {
                Section {
                    settingsRow("Purchase status", runtime.status.summary, "creditcard")
                    ForEach(runtime.products, id: \.id) { product in
                        Button { Task { await runtime.purchase(product) } } label: {
                            HStack { Text(product.displayName); Spacer(); Text(product.displayPrice) }
                        }
                        .accessibilityIdentifier("business-purchase-\(product.id)")
                    }
                    Button("Refresh purchase status") { Task { await runtime.refresh() } }
                        .accessibilityIdentifier("business-refresh-purchase-status")
                    Button("Restore purchases") { Task { await runtime.restore() } }
                        .accessibilityIdentifier("business-restore-purchases")
                } header: { Text("Product and purchase") } footer: {
                    Text("Calendar access, source explanation, review, correction, export, reset, and recovery never require a purchase.")
                }
            }

            Section {
                Button("Create support report") { createDiagnostic() }
                    .frame(minHeight: 44)
                    .accessibilityHint("Creates a report without your calendar or activity details")
                    .accessibilityIdentifier("business-create-content-free-diagnostic")
                if let diagnosticURL {
                    ShareLink(item: diagnosticURL, preview: SharePreview("Minder support report")) {
                        Label("Share support report", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("business-share-content-free-diagnostic")
                }
                Label("Minder never uploads this report automatically.", systemImage: "lock")
            } header: { Text("Support") } footer: {
                Text("This report contains app health only. It does not include calendar events, activities, or messages.")
            }
        }
        .alert("Couldn’t create diagnostic", isPresented: Binding(get: { diagnosticError != nil }, set: { if !$0 { diagnosticError = nil } })) {
            Button("Done", role: .cancel) { diagnosticError = nil }
        } message: { Text(diagnosticError ?? "Try again.") }
        .task { runtime.start() }
    }

    private var hasConfiguredProducts: Bool {
        runtime.registry.contains { $0.storeProductID != nil }
    }

    private func settingsRow(_ title: String, _ detail: String, _ image: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: image).foregroundStyle(.minderViolet).frame(width: 24)
            Text(title)
            Spacer(minLength: 12)
            Text(detail).foregroundStyle(.minderSecondaryInk).multilineTextAlignment(.trailing)
        }.accessibilityElement(children: .combine)
    }

    private func createDiagnostic() {
        do {
            let data = try runtime.makeContentFreeDiagnostic()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("minder-diagnostic-\(UUID().uuidString).json")
            try data.write(to: url, options: .atomic)
            diagnosticURL = url
        } catch { diagnosticError = "The local diagnostic receipt could not be created." }
    }
}
