import SwiftUI

struct MinderWelcomeView: View {
    var isWorking: Bool = false
    let onContinue: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: MinderLayout.sectionSpacing) {
                    Spacer(minLength: 28)

                    Image(systemName: "calendar.badge.checkmark")
                        .font(.system(size: 52))
                        .foregroundStyle(.minderViolet)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Make today easier to run")
                            .font(.largeTitle.bold())

                        Text("Add an activity, or let Minder read calendars you choose. Today then shows what is happening and what to do next.")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("welcome-create-or-calendar")
                    }

                    VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
                        welcomePoint(
                            "Choose what Minder can see",
                            detail: "Minder reads only the calendars you select."
                        )
                        welcomePoint(
                            "Keep Calendar unchanged",
                            detail: "Notes, packing, colors, and reminders stay in Minder."
                        )
                        welcomePoint(
                            "Ask only when needed",
                            detail: "Location and notification access are requested when you use those features."
                        )
                    }
                    .minderCard(.raised)

                    Button(action: onContinue) {
                        if isWorking {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("Continue").frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(MinderPrimaryButtonStyle())
                    .disabled(isWorking)
                    .accessibilityIdentifier("welcome-continue")
                }
                .padding(MinderLayout.contentInset)
            }
            .background(.minderCanvas)
            .navigationTitle("Welcome to Minder")
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled()
    }

    private func welcomePoint(_ title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.minderViolet)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.body)
                    .foregroundStyle(.minderSecondaryInk)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
