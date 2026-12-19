import SwiftUI

/// How often a source refreshes, in minutes, stored under the source's interval key. `ConditionalSubscription` registers the source again
/// as soon as the value changes.
struct RefreshRatePicker: View {
    let label: String
    @Binding var interval: Int

    private let intervals: [(label: String, minutes: Int)] = [
        ("5 minutes", 5),
        ("15 minutes", 15),
        ("30 minutes", 30),
        ("1 hour", 60),
        ("6 hours", 360),
        ("12 hours", 720)
    ]

    var body: some View {
        #if os(macOS)
        self.picker
        #else
        // Outside a Form an iOS picker shows only its value, so the row carries the label itself, like a toggle's.
        HStack {
            Text(self.label)
            Spacer()
            self.picker
                .labelsHidden()
                .pickerStyle(.menu)
        }
        #endif
    }

    private var picker: some View {
        Picker(self.label, selection: $interval) {
            ForEach(self.intervals, id: \.minutes) { option in
                Text(option.label).tag(option.minutes)
            }
        }
    }
}
