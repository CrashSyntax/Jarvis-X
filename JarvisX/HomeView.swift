import SwiftUI
import UIKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var showCamera = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                exchange
                status
                teachers
                coaching
                prompts
                controls
                if !model.interim.isEmpty {
                    Text(model.interim)
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                }
                if let notice = model.notice {
                    Text(notice)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(20)
        }
        .background(Theme.bg)
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                if let data = jpegLimited(image) {
                    model.ask("What am I looking at? Be specific and brief.", image: data)
                }
            }
            .ignoresSafeArea()
        }
    }

    private var exchange: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.phase == .listening {
                Text(model.interim.isEmpty ? "Listening. Speak to the iPhone." : model.interim)
                    .font(.title3)
                    .foregroundStyle(Theme.ink)
            } else if let reply = model.messages.last(where: { $0.role == .assistant }) {
                Text(reply.text)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
            }
            if let notice = model.notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("PERSONAL AI")
                    .font(.caption.monospaced())
                    .tracking(2)
                    .foregroundStyle(Theme.faint)
                Text("JARVIS X")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(Theme.ink)
            }
            Spacer()
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(alignment: .trailing, spacing: 2) {
                    Text(context.date.formatted(date: .omitted, time: .shortened))
                        .font(.caption.monospaced())
                        .foregroundStyle(Theme.muted)
                    Text(context.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.caption2.monospaced())
                        .foregroundStyle(Theme.faint)
                }
            }
        }
    }

    private var status: some View {
        VStack(spacing: 8) {
            row("Grok", model.grokStatus)
            row("Microphone", model.phase == .listening ? model.micStatus : model.micStatus)
            row("Glasses", model.glassesStatus)
        }
        .onAppear { model.refreshGlasses() }
    }

    private func row(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 12)
            Text(detail)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.trailing)
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
    }

    private var teachers: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Stance.allCases) { stance in
                    Button {
                        model.setStance(stance)
                    } label: {
                        Text(stance.label)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(model.stance == stance ? Theme.bg : Theme.ink)
                            .background(model.stance == stance ? Theme.cyan : Theme.surface, in: Capsule())
                            .overlay(Capsule().stroke(model.stance == stance ? Color.clear : Theme.line))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var coaching: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hands-free coach")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
            Text(model.coachStatus)
                .font(.footnote)
                .foregroundStyle(model.coaching ? Theme.cyan : Theme.muted)
            TextField("Topic: poise, the round, the room", text: Binding(
                get: { model.coachTopic },
                set: { model.coachTopic = $0 }
            ))
            .textFieldStyle(.roundedBorder)
            .disabled(model.coaching)
            HStack(spacing: 8) {
                ForEach([15.0, 30.0, 60.0, 120.0, 0.0], id: \.self) { gap in
                    chip(gap == 0 ? "Continuous" : gap < 60 ? "\(Int(gap))s" : "\(Int(gap / 60))m",
                         on: model.coachInterval == gap) {
                        model.coachInterval = gap
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach([300.0, 900.0, 1800.0, 0.0], id: \.self) { length in
                    chip(length == 0 ? "Until stop" : "\(Int(length / 60)) min",
                         on: model.coachDuration == length) {
                        model.coachDuration = length
                    }
                }
            }
            Button(model.coaching ? "Stop hands-free coach" : "Start \(model.stance.label)") {
                if model.coaching { model.stopAll() } else { model.startHandsFreeCoach() }
            }
            .buttonStyle(.borderedProminent)
            .tint(model.coaching ? .red : Theme.cyan)
            .frame(maxWidth: .infinity)
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(on ? Theme.bg : Theme.ink)
                .background(on ? Theme.cyan : Theme.surface, in: Capsule())
                .overlay(Capsule().stroke(on ? Color.clear : Theme.line))
        }
        .buttonStyle(.plain)
    }

    private var prompts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.stance.line)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            ForEach(Array(model.stance.prompts.enumerated()), id: \.offset) { _, prompt in
                Button(prompt.label) { model.ask(prompt.text) }
                    .buttonStyle(.bordered)
                    .tint(Theme.cyan)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Button(action: model.talkTapped) {
                Text(talkTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(model.phase == .listening ? .red : Theme.cyan)
            .disabled(model.phase == .thinking)

            HStack {
                Button(model.handsFreeOn ? "Hands-free on" : "Hands-free") {
                    model.setHandsFree(!model.handsFreeOn)
                }
                .buttonStyle(.bordered)
                .tint(Theme.cyan)

                Button("Look") { openCamera() }
                    .buttonStyle(.bordered)
                    .tint(Theme.cyan)
            }
        }
    }

    private var talkTitle: String {
        switch model.phase {
        case .listening: "Stop and send"
        case .thinking: "Stop"
        case .speaking: "Stop"
        case .idle: "Talk"
        }
    }

    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            model.notice = "No camera here. The simulator usually has none. Type instead, or run it on your iPhone."
            return
        }
        showCamera = true
    }
}
