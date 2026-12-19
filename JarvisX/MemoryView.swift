import SwiftUI

struct MemoryView: View {
    @Environment(AppModel.self) private var model
    @State private var title = ""
    @State private var bodyText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Memory")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.ink)
                Text("What he chose to keep. It is stored on this iPhone, not in the cloud.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)

                TextField("Title", text: $title)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                TextField("What should Jarvis X keep", text: $bodyText, axis: .vertical)
                    .lineLimit(3...6)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                Button("Keep this") {
                    model.addMemory(title: title, body: bodyText)
                    title = ""
                    bodyText = ""
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.cyan)

                ForEach(model.memories) { memory in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(memory.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Button("Delete") { model.deleteMemory(memory.id) }
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                        Text(memory.body)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(12)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(20)
        }
        .background(Theme.bg)
    }
}
