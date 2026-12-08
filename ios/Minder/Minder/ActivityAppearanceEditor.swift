import SwiftData
import SwiftUI

struct ActivityAppearanceEditor: View {
    let activity: ActivityOccurrence
    let existing: ActivityAppearanceSnapshot?
    let onSaved: (ActivityAppearanceChangeReceipt) -> Void
    let onReset: (ActivityAppearanceChangeReceipt) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var emoji: String
    @State private var color: ActivityColor
    @State private var isColorInputValid = true
    @State private var errorMessage: String?
    @State private var confirmsReset = false
    @FocusState private var emojiFocused: Bool

    private let suggestions: [(emoji: String, label: String)] = [
        ("📚", "Books"), ("⚽️", "Soccer ball"), ("🩰", "Ballet shoes"), ("🎵", "Music"),
        ("🏊", "Swimming"), ("🚗", "Car"), ("🦷", "Tooth"), ("⭐️", "Star")
    ]

    init(
        activity: ActivityOccurrence,
        existing: ActivityAppearanceSnapshot?,
        onSaved: @escaping (ActivityAppearanceChangeReceipt) -> Void,
        onReset: @escaping (ActivityAppearanceChangeReceipt) -> Void
    ) {
        self.activity = activity
        self.existing = existing
        self.onSaved = onSaved
        self.onReset = onReset
        _emoji = State(initialValue: existing?.emoji ?? activity.emoji)
        _color = State(initialValue: existing?.color ?? activity.color)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Activity") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(activity.title)
                            .font(.headline)
                        Text(activity.start.formatted(date: .abbreviated, time: .shortened))
                            .foregroundStyle(.secondary)
                        if let source = activity.sourceCalendarTitle {
                            Text("From \(source) · read-only")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Label(
                        "This changes how every occurrence of this calendar activity appears in Minder. It never changes your Calendar events.",
                        systemImage: "calendar.badge.checkmark"
                    )
                    .font(.subheadline)
                }

                Section("Preview") {
                    HStack(spacing: 12) {
                        Text(emoji.isEmpty ? "📅" : emoji)
                            .font(.title2)
                            .frame(width: 48, height: 48)
                            .background(color.color.opacity(0.28), in: RoundedRectangle(cornerRadius: 15))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(activity.title)
                                .font(.headline)
                            Text(activity.start.formatted(date: .omitted, time: .shortened))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(color.timingTextColor)
                        }
                        Spacer()
                    }
                    .padding(.leading, 6)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(color.color)
                            .frame(width: 4)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Appearance preview")
                    .accessibilityValue("\(emoji.isEmpty ? "Calendar" : emoji), \(activity.title), \(color.label) color, \(color.hex)")
                    .listRowBackground(color.color.opacity(0.16))
                }

                Section("Emoji") {
                    HStack(spacing: 8) {
                        TextField("Emoji", text: $emoji)
                            .font(.title2)
                            .focused($emojiFocused)
                            .accessibilityHint("Enter one emoji")
                            .accessibilityIdentifier("activity-emoji-field")
                        if !emoji.isEmpty {
                            Button {
                                emoji = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Clear emoji")
                        }
                    }

                    Text("Quick picks")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 44, maximum: 44), spacing: 8)],
                        spacing: 8
                    ) {
                        ForEach(suggestions, id: \.emoji) { suggestion in
                            Button {
                                emoji = suggestion.emoji
                            } label: {
                                Text(suggestion.emoji)
                                    .font(.title2)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        emoji == suggestion.emoji
                                            ? color.color.opacity(0.28)
                                            : Color.secondary.opacity(0.10),
                                        in: RoundedRectangle(cornerRadius: 12)
                                    )
                                    .overlay {
                                        if emoji == suggestion.emoji {
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(color.timingTextColor, lineWidth: 2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(suggestion.label) emoji, suggested emoji")
                            .accessibilityValue(emoji == suggestion.emoji ? "Selected" : "Not selected")
                        }
                    }
                }

                Section("Appearance") {
                    ActivityColorSelection(
                        selection: $color,
                        isHexValid: $isColorInputValid,
                        identifierPrefix: "activity-appearance"
                    )
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("activity-appearance-error")
                    }
                }

                Section {
                    Button("Save appearance") { save() }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(!ActivityAppearanceValidator.isValidEmoji(emoji) || !isColorInputValid)
                        .accessibilityIdentifier("save-activity-appearance")
                        .accessibilityLabel("Save emoji and color for \(activity.title)")

                    if existing != nil {
                        Button("Use Minder defaults", role: .destructive) {
                            confirmsReset = true
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityHint("Restore Minder's default emoji and color without changing Calendar or other Minder details")
                        .accessibilityIdentifier("use-minder-defaults-imported")
                        .alert("Use Minder defaults?", isPresented: $confirmsReset) {
                            Button("Use Minder defaults", role: .destructive, action: useMinderDefaults)
                            Button("Keep custom appearance", role: .cancel) {}
                        } message: {
                            Text("Every occurrence with this exact Calendar activity identity will return to Minder’s default emoji and color. Calendar facts, Minder details, packing, completion, and other activities stay unchanged.")
                                .accessibilityIdentifier("imported-appearance-reset-scope")
                        }
                    }
                }
            }
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func save() {
        guard isColorInputValid else {
            errorMessage = "Enter a color as #RRGGBB before saving."
            return
        }
        do {
            let receipt = try ActivityAppearanceStore.saveWithReceipt(
                emoji: emoji,
                colorRaw: color.rawValue,
                for: ActivityAppearanceIdentity(activity: activity),
                in: modelContext
            )
            dismiss()
            Task { @MainActor in onSaved(receipt) }
        } catch ActivityAppearanceValidationError.invalidEmoji {
            errorMessage = "Choose exactly one emoji before saving."
            emojiFocused = true
        } catch {
            errorMessage = "Minder could not save this emoji and color. Try again."
        }
    }

    private func useMinderDefaults() {
        do {
            guard let receipt = try ActivityAppearanceStore.removeWithReceipt(
                for: ActivityAppearanceIdentity(activity: activity),
                in: modelContext
            ) else {
                errorMessage = "That custom appearance is no longer available."
                return
            }
            dismiss()
            Task { @MainActor in onReset(receipt) }
        } catch {
            errorMessage = "Minder could not restore its default appearance. Try again."
        }
    }
}

/// Shared appearance controls for imported and Minder-owned activities. A custom
/// value is stored as canonical uppercase `#RRGGBB`; matching a preset returns to
/// that preset's stable raw value.
struct ActivityColorSelection: View {
    @Binding var selection: ActivityColor
    @Binding var isHexValid: Bool
    let identifierPrefix: String

    @State private var hexText: String

    init(
        selection: Binding<ActivityColor>,
        isHexValid: Binding<Bool>,
        identifierPrefix: String
    ) {
        _selection = selection
        _isHexValid = isHexValid
        self.identifierPrefix = identifierPrefix
        _hexText = State(initialValue: selection.wrappedValue.hex)
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
            ForEach(ActivityColor.allCases, id: \.self) { choice in
                Button {
                    selection = choice
                    hexText = choice.hex
                    isHexValid = true
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(choice.color)
                            .overlay {
                                Circle().stroke(.primary, lineWidth: selection == choice ? 2 : 0)
                            }
                            .frame(width: 24, height: 24)
                        Text(choice.label)
                        Spacer(minLength: 0)
                        Image(systemName: selection == choice ? "checkmark.circle.fill" : "circle")
                            .imageScale(.large)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .tint(selection == choice ? choice.color : .secondary)
                .accessibilityLabel("\(choice.label) color, \(selection == choice ? "selected" : "not selected")")
                .accessibilityValue(selection == choice ? "Selected" : "Not selected")
                .accessibilityIdentifier("\(identifierPrefix)-preset-\(choice.rawValue)")
            }
        }

        ColorPicker(
            "Custom color",
            selection: Binding(
                get: { selection.color },
                set: { pickerColor in
                    guard let selected = ActivityColor(color: pickerColor) else { return }
                    selection = selected
                    hexText = selected.hex
                    isHexValid = true
                }
            )
        )
        .frame(minHeight: 44)
        .accessibilityHint("Choose any color. The hex value below updates to match.")
        .accessibilityIdentifier("\(identifierPrefix)-color-picker")

        TextField("Custom hex color", text: $hexText)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .fontDesign(.monospaced)
            .frame(minHeight: 44)
            .accessibilityIdentifier("\(identifierPrefix)-hex")
            .onChange(of: hexText) { _, newValue in
                updateHex(newValue)
            }
            .onChange(of: selection) { _, newValue in
                if hexText != newValue.hex {
                    hexText = newValue.hex
                }
            }

        if !isHexValid {
            Label("Enter a color as #RRGGBB, for example #2F80ED.", systemImage: "exclamationmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
                .accessibilityIdentifier("\(identifierPrefix)-hex-error")
        }

        Text("Selected: \(selection.label). Color helps identify this activity. It never means done, urgent, or permission granted.")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    private func updateHex(_ value: String) {
        guard let selected = ActivityColor(rawValue: value) else {
            isHexValid = false
            return
        }
        selection = selected
        isHexValid = true
    }
}
