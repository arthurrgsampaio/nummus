import SwiftData
import SwiftUI

struct InfrastructureView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @State private var count: Int?
    @State private var counterError: String?
    @State private var isSchedulingNotification = false
    @State private var notificationMessage = ""
    @State private var showsNotificationResult = false

    private var theme: NummusTheme { NummusTheme(colorScheme: colorScheme) }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                brand
                counterCard
                Button {
                    Task { await scheduleNotification() }
                } label: {
                    Label("Send test notification", systemImage: "bell")
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(theme.accent)
                .disabled(isSchedulingNotification)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background(theme.background.ignoresSafeArea())
        .foregroundStyle(theme.text)
        .task { loadCounter() }
        .alert("Test notification", isPresented: $showsNotificationResult) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(notificationMessage)
        }
    }

    private var brand: some View {
        VStack(spacing: 12) {
            Text("N")
                .font(.system(size: 38, weight: .semibold))
                .frame(width: 60, height: 60)
                .overlay(Circle().strokeBorder(theme.accent, lineWidth: 1))
                .frame(width: 84, height: 84)
                .foregroundStyle(theme.accent)
                .background(theme.accentSurface, in: RoundedRectangle(cornerRadius: 20))
                .accessibilityHidden(true)
            Text("Nummus")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Your time. Your money. Your future.")
                .font(.body)
                .foregroundStyle(theme.secondaryText)
                .multilineTextAlignment(.center)
        }
    }

    private var counterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Test counter")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if let count {
                Text(count, format: .number)
                    .font(.largeTitle.bold().monospacedDigit())
            }

            if let counterError {
                Label(counterError, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(theme.error)
            }

            if count == nil {
                if counterError == nil {
                    ProgressView("Loading counter")
                } else {
                    counterButton("Try again", systemImage: "arrow.clockwise", action: loadCounter)
                }
            } else {
                counterButton("Increment counter", systemImage: "plus", action: incrementCounter)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 17))
    }

    private func counterButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(theme.onAccent)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
    }

    private func loadCounter() {
        do {
            count = try InfrastructureCounter.read(in: modelContext)
            counterError = nil
        } catch {
            counterError = "The counter could not be loaded."
        }
    }

    private func incrementCounter() {
        do {
            count = try InfrastructureCounter.increment(in: modelContext)
            counterError = nil
        } catch InfrastructureCounter.CounterError.limitReached {
            counterError = "The counter has reached its limit."
        } catch {
            counterError = "The counter could not be saved. Try again."
        }
    }

    private func scheduleNotification() async {
        guard !isSchedulingNotification else { return }
        isSchedulingNotification = true
        defer { isSchedulingNotification = false }

        do {
            let scheduled = try await LocalTestNotification.schedule()
            notificationMessage =
                scheduled
                ? "Scheduled for 10 seconds from now. Return to the Home Screen to check delivery."
                : "Notifications are off. You can enable them in Settings."
        } catch {
            notificationMessage = "The test notification could not be scheduled. Try again."
        }
        showsNotificationResult = true
    }
}
