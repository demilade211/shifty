import SwiftUI
import ShiftyCore

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @State private var key = ""
    @State private var hasKey = KeychainStore.hasKey
    @State private var problem = ""

    var body: some View {
        Form {
            Section("OpenAI API key") {
                SecureField(hasKey ? "Saved. Paste a new key to replace it" : "Paste your key (starts with sk-)", text: $key)
                    .onSubmit(save)
                HStack {
                    Button("Save key", action: save).disabled(key.isEmpty)
                    if hasKey { Button("Remove key", role: .destructive, action: remove) }
                    Spacer()
                    if !problem.isEmpty {
                        Text(problem).foregroundStyle(Theme.error)
                    } else if hasKey {
                        Label("Stored in your Keychain", systemImage: "checkmark.circle").foregroundStyle(Theme.success)
                    }
                }
            }
            Section("Spending") {
                LabeledContent("Estimated this month", value: preferences.spentThisMonth, format: .currency(code: "USD").precision(.fractionLength(3)))
                TextField("Monthly limit (USD)", value: $preferences.monthlyLimit, format: .number.precision(.fractionLength(0...2)))
            }
            Section("Listening") {
                Toggle(isOn: $preferences.listensForName) {
                    Text("Listen for “Shifty”")
                    Text("Control+Option+L. Your Mac listens for the name by itself, free of charge. Say “Shifty, stop listening” to turn it off.")
                }
                Toggle(isOn: $preferences.usesAccurateDictation) {
                    Text("Accurate dictation")
                    Text("OpenAI turns your speech into words, for about 2 cents a minute of talking. It gets the sound of your question and up to 4 seconds before Shifty heard its name. When off, your Mac does it, free but less accurate.")
                }
                VStack(alignment: .leading, spacing: 4) {
                    TextField("Names I often say", text: $preferences.knownWords, prompt: Text("iShowSpeed, Dana, Figma"))
                    Text("People, channels, apps or places, separated by commas. Dictation gets names wrong unless it knows them.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("About you") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("How Shifty should work for you")
                    TextEditor(text: $preferences.customInstructions)
                        .font(.body).frame(height: 70)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                    Text("For example: “Use WhatsApp Web. Keep answers short. My CV is in Documents.” Sent with every question.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if preferences.memory.notes.isEmpty {
                    Text("Nothing remembered yet. Say “Shifty, remember that…”").foregroundStyle(.secondary)
                } else {
                    ForEach(preferences.memory.notes, id: \.self) { note in
                        HStack {
                            Text(note)
                            Spacer()
                            Button { preferences.forget(note) } label: { Image(systemName: "xmark.circle.fill") }
                                .buttonStyle(.borderless).foregroundStyle(.secondary).help("Forget this")
                        }
                    }
                    Button("Forget everything", role: .destructive) { preferences.forget("everything") }
                }
            }
            Section("Routines") {
                if preferences.routines.isEmpty {
                    Text("None yet. Say “Shifty, every weekday at 9, find new remote React jobs.”").foregroundStyle(.secondary)
                } else {
                    ForEach($preferences.routines) { $routine in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(routine.task).lineLimit(2)
                                Text(routine.when + (routine.failures > 0 ? " · failed \(routine.failures) times" : ""))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("On", isOn: Binding(get: { !routine.isPaused }, set: { routine.isPaused = !$0; if $0 { routine.failures = 0 } }))
                                .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                            Button { preferences.removeRoutine(routine.id) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).foregroundStyle(.secondary).help("Delete this routine")
                        }
                    }
                }
                Text("Each run costs about as much as asking it yourself. Runs only while your Mac is awake and unlocked.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Companion") {
                Picker(selection: $preferences.actionSpeed) {
                    ForEach(ActionSpeed.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Text("Action speed")
                    Text("How fast Shifty moves and types. Say “slow down” or “go faster” while it works.")
                }
                Toggle("Show companion beside the cursor", isOn: $preferences.showsCompanion)
                Toggle(isOn: $preferences.offersMorningTasks) {
                    Text("Suggest tasks each morning")
                    Text("Once a day before noon, up to 3 ideas from your notes and recent jobs. About 0.1¢ a day.")
                }
                Toggle(isOn: $preferences.showsPhotos) {
                    Text("Show photos with answers")
                    Text("Free pictures from Wikipedia. Only general search words, like “V8 engine”, are sent there.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 760)
    }

    private func save() {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("sk-"), trimmed.count >= 20, !trimmed.contains(where: \.isWhitespace) else {
            problem = "That does not look like an OpenAI key."
            return
        }
        problem = KeychainStore.save(trimmed) ? "" : "Could not save to Keychain."
        hasKey = KeychainStore.hasKey
        if problem.isEmpty { key = "" }
    }

    private func remove() {
        problem = KeychainStore.delete() ? "" : "Could not remove the key."
        hasKey = KeychainStore.hasKey
    }
}
