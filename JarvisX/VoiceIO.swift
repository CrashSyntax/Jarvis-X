import AVFoundation
import Foundation
import Speech

enum AudioRoute {
    /// Opens the Ray-Ban mic. The glasses only send a microphone over the headset
    /// profile. Media playback alone can use them as speakers and still hear nothing.
    static func prepareForGlasses() throws -> String {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetooth]
        )
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        return preferGlassesMic(session)
    }

    /// Uses the glasses as the speaker when iOS already has them connected.
    /// The glasses microphone still requires Meta's kit and a verified developer account.
    static func linkGlasses() -> String {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.allowBluetoothA2DP])
        try? session.setActive(true, options: .notifyOthersOnDeactivation)
        let outputs = session.currentRoute.outputs
        let names = outputs.map(\.portName).joined(separator: ", ")
        let lowered = names.lowercased()
        let bluetooth = outputs.contains { $0.portType == .bluetoothA2DP || $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE }
        if lowered.contains("ray") || lowered.contains("meta") || lowered.contains("oakley") {
            return "Linked. \(names) will play the voice."
        }
        if bluetooth {
            return "Linked to \(names). Speak to the iPhone."
        }
        return "Not linked. Pair the glasses in iPhone Bluetooth, then open Jarvis X."
    }

    static func preferGlassesMic(_ session: AVAudioSession = .sharedInstance()) -> String {
        let inputs = session.availableInputs ?? []
        if let headset = inputs.first(where: { $0.portType == .bluetoothHFP }) {
            try? session.setPreferredInput(headset)
            return headset.portName
        }
        if let phone = inputs.first(where: { $0.portType == .builtInMic }) {
            try? session.setPreferredInput(phone)
            let output = session.currentRoute.outputs.map(\.portName).joined(separator: ", ")
            let lowered = output.lowercased()
            if lowered.contains("ray") || lowered.contains("meta") {
                return "iPhone mic. The glasses can speak, but their mic is not available."
            }
            return phone.portName
        }
        return session.currentRoute.inputs.first?.portName ?? "iPhone Microphone"
    }
}

@MainActor
final class Ear {
    private let audio = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var stopping = false
    private var tapped = false
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    func authorize() async -> Bool {
        let speech: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        let mic = await AVAudioApplication.requestRecordPermission()
        return speech == .authorized && mic
    }

    func start(
        onPartial: @escaping @MainActor (String) -> Void,
        onFinal: @escaping @MainActor (String) -> Void,
        onFailure: @escaping @MainActor () -> Void
    ) async throws -> String {
        stop()
        audio.reset()
        guard let recognizer, recognizer.isAvailable else { throw GrokError.mic }
        let route = try AudioRoute.prepareForGlasses()
        try await Task.sleep(nanoseconds: 300_000_000)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        self.request = request
        stopping = false

        let input = audio.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw GrokError.mic }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            request.append(buffer)
        }
        tapped = true
        audio.prepare()
        try audio.start()

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    if result.isFinal {
                        onFinal(text)
                    } else {
                        onPartial(text)
                    }
                } else if error != nil, !self.stopping {
                    onFailure()
                }
            }
        }
        return route
    }

    func stop() {
        stopping = true
        if audio.isRunning { audio.stop() }
        if tapped {
            audio.inputNode.removeTap(onBus: 0)
            tapped = false
        }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }
}

@MainActor
final class Speaker {
    private var player: AVAudioPlayer?

    func playAndWait(_ data: Data) async throws {
        let session = AVAudioSession.sharedInstance()
        let glassesMic = session.currentRoute.inputs.contains { $0.portType == .bluetoothHFP }
        if glassesMic {
            try session.setCategory(
                .playAndRecord,
                mode: .voiceChat,
                options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
            )
        } else {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.allowBluetoothA2DP])
        }
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        let player = try AVAudioPlayer(data: data)
        player.prepareToPlay()
        guard player.play() else { throw GrokError.playback }
        self.player = player
        while player.isPlaying {
            try await Task.sleep(nanoseconds: 120_000_000)
        }
        if self.player === player { self.player = nil }
    }

    func stop() {
        player?.stop()
        player = nil
    }
}
