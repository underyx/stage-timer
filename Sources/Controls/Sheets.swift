import SwiftUI

/// What the controls put up over the clock, one at a time.
enum ControlSheet: String, Identifiable {
    case settings, message, time

    var id: String { rawValue }
}

struct SheetContent: View {
    var sheet: ControlSheet

    var body: some View {
        Group {
            switch sheet {
            case .settings: SettingsSheet()
            case .message: MessageSheet()
            case .time: TimeSheet()
            }
        }
        .scrollContentBackground(.hidden)
        .presentationBackground(Palette.sheet)
        .tint(Palette.amber.color)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Settings

/// What is decided once, or before a talk.
struct SettingsSheet: View {
    @Environment(TimerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    Picker("Turn amber at", selection: $model.warnAt) {
                        Text("Never").tag(TimeInterval(0))
                        Text("30 s left").tag(TimeInterval(30))
                        Text("1 min left").tag(TimeInterval(60))
                        Text("2 min left").tag(TimeInterval(120))
                        Text("5 min left").tag(TimeInterval(300))
                    }
                    Toggle("Keep counting past zero", isOn: $model.countOvertime)
                } header: {
                    Text("Countdown")
                } footer: {
                    Text("A countdown shorter than twice that turns amber halfway.")
                }

                Section {
                    Toggle("Show the time of day", isOn: $model.showClock)
                    // Only in a build that has the background mode for it.
                    if LockKeepalive.isAvailable {
                        Toggle("Keep running when locked", isOn: $model.keepRunningWhenLocked)
                    }
                } header: {
                    Text("On the screen")
                } footer: {
                    Text("In the corner of a connected display, and of this device while the clock fills it.")
                }

                DisplaySection()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.tint(Palette.text) }
            }
        }
    }
}

/// What is connected, and the window for a display that extends the desktop.
private struct DisplaySection: View {
    @Environment(TimerModel.self) private var model

    var body: some View {
        let windows = UIApplication.shared.supportsMultipleScenes
        Section {
            LabeledContent("Showing on", value: DisplayWords.short(model.displays))
            if model.displays.values.contains(.window) {
                Button("Close the display window") { DisplaySceneDelegate.closeWindows() }
            } else if windows {
                Button("Open a display window") { DisplaySceneDelegate.open() }
            }
        } header: {
            Text("Display")
        } footer: {
            Text(DisplayWords.hint(model.displays, windows: windows))
        }
    }
}

// MARK: - The message

/// Writes the line for the speaker. It is a draft until Done, so that nobody in the room reads
/// along while it is typed.
struct MessageSheet: View {
    @Environment(TimerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @FocusState private var writing: Bool

    private static let ready = ["Wrap up", "5 minutes left", "Questions", "Speak up", "Break"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Message to the speaker", text: $draft)
                        .focused($writing)
                        .submitLabel(.done)
                        .onSubmit { keep(draft) }
                } footer: {
                    Text(model.showMessage
                        ? "This one is on the screen. Done puts the new one in its place."
                        : "It goes on the screen when you tap Show.")
                }
                Section {
                    ForEach(Self.ready, id: \.self) { text in
                        Button(text) { keep(text) }.foregroundStyle(Palette.text)
                    }
                }
            }
            .navigationTitle("Message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(Palette.text) }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { keep(draft) }.tint(Palette.text) }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { draft = model.message }
    }

    private func keep(_ text: String) {
        model.message = text
        dismiss()
    }
}

// MARK: - The time

/// Hours, minutes and seconds on wheels: the length before a start, and what the clock should
/// read now once there is a run.
struct TimeSheet: View {
    @Environment(TimerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var h = 0
    @State private var m = 0
    @State private var s = 0

    var body: some View {
        let total = TimeInterval(h * 3600 + m * 60 + s)
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 0) {
                    wheel($h, 0..<24, "h")
                    wheel($m, 0..<60, "min")
                    wheel($s, 0..<60, "s")
                }
                if !model.isPristine {
                    Text(model.isRunning ? "The clock goes on from this time when you tap Set." : "The clock is set to this time.")
                        .font(.footnote)
                        .foregroundStyle(Palette.secondary)
                }
            }
            .padding(.horizontal)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(Palette.text) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        model.setReading(total)
                        dismiss()
                    }
                    .tint(Palette.text)
                    .disabled(total == 0 && model.mode == .countdown)
                }
            }
        }
        .presentationDetents([.height(340)])
        .onAppear {
            let shown = Int(max(model.reading.remaining?.rounded(.up) ?? model.elapsed, 0))
            (h, m, s) = (min(shown / 3600, 23), shown / 60 % 60, shown % 60)
        }
    }

    private var title: String {
        switch model.mode {
        case .stopwatch: "Time on the stopwatch"
        case .countdown: model.isPristine ? "Length" : "Time left"
        }
    }

    private func wheel(_ value: Binding<Int>, _ range: Range<Int>, _ unit: String) -> some View {
        Picker(unit, selection: value) {
            ForEach(range, id: \.self) { Text("\($0) \(unit)").monospacedDigit().tag($0) }
        }
        .pickerStyle(.wheel)
    }
}
