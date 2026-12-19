import SwiftUI

struct ChatView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            chat
        }
    }

    private var chat: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    if model.messages.isEmpty {
                        Text("Say Hey Jarvis, or type. The iPhone voice is not used.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(20)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(model.messages) { turn in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(label(turn))
                                        .font(.caption.monospaced())
                                        .foregroundStyle(Theme.faint)
                                    Text(turn.text)
                                        .font(.body)
                                        .foregroundStyle(turn.role == .note ? Theme.muted : Theme.ink)
                                }
                                .padding(.leading, 10)
                                .overlay(alignment: .leading) {
                                    Rectangle()
                                        .fill(turn.role == .assistant ? Theme.cyan : Theme.line)
                                        .frame(width: 2)
                                }
                                .id(turn.id)
                            }
                            if !model.interim.isEmpty {
                                Text(model.interim)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.muted)
                                    .id("interim")
                            }
                        }
                        .padding(20)
                    }
                }
                .onChange(of: model.messages.count) { _, _ in
                    if let last = model.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField(model.phase == .listening ? "Listening" : "Ask Jarvis X", text: fieldText, axis: .vertical)
                    .focused($typing)
                    .lineLimit(1...4)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(model.phase == .listening ? Theme.cyan : Theme.line))
                Button(model.phase == .listening ? "Stop" : "Talk") {
                    typing = false
                    model.talkTapped()
                }
                .buttonStyle(.borderedProminent)
                .tint(model.phase == .listening ? .red : Theme.cyan)
                .disabled(model.phase == .thinking || model.phase == .speaking)
                Button("Send") { send() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.cyan)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.phase == .thinking)
            }
            .padding(16)
        }
        .background(Theme.bg)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Chat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") { model.clearConversation() }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typing = false }
            }
        }
    }

    private var fieldText: Binding<String> {
        Binding(
            get: { model.phase == .listening && !model.interim.isEmpty ? model.interim : draft },
            set: { draft = $0 }
        )
    }

    private func label(_ turn: Turn) -> String {
        switch turn.role {
        case .user: "YOU"
        case .assistant: model.role.label.uppercased()
        case .note: "NOTICE"
        }
    }

    private func send() {
        let text = draft
        draft = ""
        typing = false
        model.ask(text)
    }
}
