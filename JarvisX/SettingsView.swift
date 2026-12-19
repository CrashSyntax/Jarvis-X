import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var keyDraft = ""
    @FocusState private var typing: Bool

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("You") {
                    TextField("Name", text: $model.name)
                        .focused($typing)
                }
                Section {
                    SecureField("xAI key", text: $keyDraft)
                        .focused($typing)
                    Button("Save key") {
                        model.saveKey(keyDraft)
                        keyDraft = ""
                        typing = false
                    }
                    Button("Forget key", role: .destructive) { model.forgetKey() }
                    Text(model.hasKey ? "A key is saved in the iPhone Keychain." : "No key saved yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Test connection") { model.testConnection() }
                    Text(model.grokStatus)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Grok")
                } footer: {
                    Text("The key stays on this iPhone. Chat and voice both use it. Model grok-4.5.")
                }
                Section("Voice") {
                    Picker("Voice", selection: $model.role) {
                        ForEach(VoiceRole.allCases) { role in
                            Text(role.label).tag(role)
                        }
                    }
                    Text(model.role.blurb)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Slider(value: $model.speed, in: 0.85...1.25, step: 0.05)
                    Text("Speed \(model.speed, specifier: "%.2f")")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Play sample") { model.playSample() }
                    Text("Grok speaks. The iPhone voice is not used.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("This build") {
                    Text("The glasses play the reply. Speak to the iPhone. Their mic is not available to this app. Look uses the iPhone camera.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = false }
                }
            }
        }
    }
}
