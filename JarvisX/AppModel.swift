import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    var name: String = "Billy" { didSet { persist() } }
    var role: VoiceRole = .jarvis { didSet { persist() } }
    var stance: Stance = .jarvis { didSet { persist() } }
    var speed: Double = 1 { didSet { persist() } }
    var messages: [Turn] = []
    var memories: [Memory] = Memory.seed
    var phase: Phase = .idle
    var interim = ""
    var grokStatus = "Not checked"
    var micStatus = "Not requested"
    var glassesStatus = "Checking…"
    var notice: String?
    var hasKey = false
    var coaching = false
    var coachInterval: TimeInterval = 30
    var coachDuration: TimeInterval = 0
    var coachTopic = ""
    var coachStatus = "Off"

    private let ear = Ear()
    private let speaker = Speaker()
    private var ready = false
    private var generation = 0
    private var handsFree = false
    private var silence: Task<Void, Never>?
    private var listenFailures = 0
    private var coachTask: Task<Void, Never>?

    init() {
        if let snap = Snapshot.load() {
            name = snap.name
            role = snap.role
            stance = snap.stance
            speed = snap.speed
            messages = snap.messages
            memories = snap.memories
        }
        hasKey = KeychainStore.load() != nil
        ready = true
        refreshGlasses()
    }

    func refreshGlasses() {
        glassesStatus = AudioRoute.linkGlasses()
    }

    func setStance(_ next: Stance) {
        stance = next
        if next == .moneypenny { role = .moneypenny }
    }

    func talkTapped() {
        if phase == .speaking || phase == .thinking {
            stopAll()
            return
        }
        if phase == .listening {
            let heard = interim
            handsFree = false
            stopListening()
            if heard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                phase = .idle
            } else {
                ask(heard)
            }
            return
        }
        handsFree = false
        startListening()
    }

    func setHandsFree(_ on: Bool) {
        if !on {
            handsFree = false
            stopAll()
            return
        }
        stopCoaching()
        if phase != .idle { stopAll() }
        handsFree = true
        startListening()
    }

    var handsFreeOn: Bool { handsFree }

    func startCoaching() {
        let typed = coachTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        let topic = typed.isEmpty ? stance.line : typed
        if typed.isEmpty { coachTopic = topic }
        stopAll()
        coaching = true
        notice = nil
        let gen = generation
        let started = Date()
        let gap = coachInterval
        let limit = coachDuration
        let teacher = stance
        let voice = role
        let system = """
        You are coaching \(name) aloud as \(teacher.label). Topic: \(topic).
        \(teacher.manner)
        \(voice.tone)
        Each cue is spoken through a small speaker. One or two short sentences. No markdown, no lists, no stage directions.
        Stay on the topic. Do not repeat a cue you already gave. If the teacher has fixed lines, use only those.
        """
        coachStatus = "Starting…"
        coachTask = Task { [weak self] in
            guard let self else { return }
            var said: [String] = []
            while !Task.isCancelled, gen == self.generation, self.coaching {
                if limit > 0, Date().timeIntervalSince(started) >= limit { break }
                let line: String
                do {
                    self.phase = .thinking
                    self.coachStatus = "Writing the next cue…"
                    line = try await GrokClient.cue(
                        apiKey: KeychainStore.load() ?? "",
                        system: system,
                        topic: topic,
                        said: said
                    )
                } catch {
                    if gen == self.generation {
                        let reason = (error as? LocalizedError)?.errorDescription ?? "Coaching stopped."
                        self.notice = reason
                        self.coachStatus = reason
                        self.coaching = false
                    }
                    break
                }
                guard gen == self.generation, self.coaching else { break }
                said.append(line)
                if said.count > 24 { said.removeFirst(said.count - 24) }
                self.messages.append(Turn(role: .assistant, text: line))
                self.trimMessages()
                self.persist()
                self.coachStatus = limit == 0 ? "On until you stop" : "On for \(Self.span(limit))"
                do {
                    try await self.speak(line, gen: gen)
                } catch {
                    if gen == self.generation {
                        self.notice = "Coaching stopped. Voice failed."
                        self.coachStatus = "Voice failed."
                    }
                    break
                }
                guard gen == self.generation, self.coaching else { break }
                if limit > 0, Date().timeIntervalSince(started) >= limit { break }
                if gap > 0 {
                    self.coachStatus = "Next cue in \(Self.span(gap))"
                    try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000))
                }
            }
            if gen == self.generation {
                self.coaching = false
                if self.coachStatus == "Starting…" || self.coachStatus.hasPrefix("On") || self.coachStatus.hasPrefix("Next") || self.coachStatus.hasPrefix("Writing") {
                    self.coachStatus = "Off"
                }
                self.phase = .idle
            }
        }
    }

    func stopCoaching() {
        coaching = false
        coachTask?.cancel()
        coachTask = nil
        coachStatus = "Off"
    }

    private static func span(_ seconds: TimeInterval) -> String {
        if seconds < 60 { return "\(Int(seconds))s" }
        return "\(Int(seconds / 60)) min"
    }

    func ask(_ text: String, image: Data? = nil) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty || image != nil else { return }
        stopListening()
        let spoken = question.isEmpty ? "What am I looking at? Be specific and brief." : question
        messages.append(Turn(role: .user, text: spoken))
        trimMessages()
        notice = nil
        phase = .thinking
        persist()
        let gen = generation
        let key = KeychainStore.load() ?? ""
        let system = Prompt.system(name: name, role: role, stance: stance, memories: memories)
        let history = messages
        Task {
            do {
                let reply = try await GrokClient.complete(apiKey: key, system: system, history: history, image: image)
                guard gen == generation else { return }
                messages.append(Turn(role: .assistant, text: reply))
                trimMessages()
                grokStatus = "Connected"
                persist()
                try await speak(reply, gen: gen)
            } catch {
                guard gen == generation else { return }
                let line = (error as? LocalizedError)?.errorDescription ?? "Jarvis X couldn't answer."
                notice = line
                grokStatus = line
                messages.append(Turn(role: .note, text: line))
                phase = .idle
                persist()
            }
        }
    }

    func testConnection() {
        notice = nil
        grokStatus = "Checking"
        Task {
            do {
                try await GrokClient.ping(apiKey: KeychainStore.load() ?? "")
                grokStatus = "Connected"
            } catch {
                let line = (error as? LocalizedError)?.errorDescription ?? "Connection failed."
                grokStatus = line
                notice = line
            }
        }
    }

    func playSample() {
        let gen = generation
        Task {
            do {
                try await speak(role.sample, gen: gen)
            } catch {
                guard gen == generation else { return }
                notice = (error as? LocalizedError)?.errorDescription ?? "Voice failed."
                phase = .idle
            }
        }
    }

    func saveKey(_ secret: String) {
        do {
            try KeychainStore.save(secret)
            hasKey = true
            notice = nil
            grokStatus = "Key saved"
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "The key could not be saved."
        }
    }

    func forgetKey() {
        KeychainStore.clear()
        hasKey = false
        grokStatus = "Key removed"
    }

    func addMemory(title: String, body: String) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanBody.isEmpty else { return }
        memories.insert(Memory(title: cleanTitle, body: cleanBody), at: 0)
        if memories.count > 40 { memories = Array(memories.prefix(40)) }
        persist()
    }

    func deleteMemory(_ id: UUID) {
        memories.removeAll { $0.id == id }
        persist()
    }

    func clearConversation() {
        stopAll()
        messages = []
        persist()
    }

    func enteredBackground() {
        handsFree = false
        stopCoaching()
        stopAll()
    }

    private func startListening() {
        guard phase != .thinking, phase != .speaking else { return }
        Task {
            let allowed = await ear.authorize()
            guard allowed else {
                micStatus = "Permission blocked"
                notice = "Allow the microphone and speech recognition in Settings."
                handsFree = false
                phase = .idle
                return
            }
            do {
                speaker.stop()
                let route = try await ear.start { [weak self] partial in
                    guard let self else { return }
                    self.interim = partial
                    self.armSilence()
                } onFinal: { [weak self] final in
                    self?.silence?.cancel()
                    self?.consume(final)
                } onFailure: { [weak self] in
                    self?.listenFailed()
                }
                phase = .listening
                listenFailures = 0
                micStatus = handsFree ? "\(route). Say Hey Jarvis." : route
                interim = ""
            } catch {
                micStatus = "Unavailable"
                notice = "The microphone is not available. Type instead."
                phase = .idle
                handsFree = false
            }
        }
    }

    private func listenFailed() {
        guard phase == .listening else { return }
        stopListening()
        interim = ""
        listenFailures += 1
        if handsFree && listenFailures < 3 {
            notice = "Still listening. Speak to the iPhone, not the glasses."
            startListening()
        } else {
            handsFree = false
            phase = .idle
            notice = "I didn't hear you. Speak to the iPhone, then tap Talk."
        }
    }

    private func armSilence() {
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard let self, !Task.isCancelled, self.phase == .listening else { return }
            let heard = self.interim.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !heard.isEmpty else { return }
            self.consume(heard)
        }
    }

    private func consume(_ text: String) {
        guard phase == .listening else { return }
        stopListening()
        interim = ""
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            phase = .idle
            if handsFree { startListening() }
            return
        }
        if handsFree {
            let lower = cleaned.lowercased()
            guard let range = lower.range(of: "hey jarvis") else {
                startListening()
                return
            }
            let rest = cleaned[range.upperBound...]
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet.punctuationCharacters))
            if rest.isEmpty {
                let gen = generation
                Task { try? await self.speak("Yes, \(self.name).", gen: gen) }
            } else {
                ask(rest)
            }
            return
        }
        ask(cleaned)
    }

    private func speak(_ text: String, gen: Int) async throws {
        guard gen == generation else { return }
        stopListening()
        phase = .speaking
        let data = try await GrokClient.speak(
            apiKey: KeychainStore.load() ?? "",
            text: text,
            voiceID: role.voiceID,
            speed: speed
        )
        guard gen == generation else { return }
        try await speaker.playAndWait(data)
        guard gen == generation else { return }
        phase = .idle
        if handsFree { startListening() }
    }

    private func stopListening() {
        silence?.cancel()
        ear.stop()
        if phase == .listening { phase = .idle }
    }

    func stopAll() {
        generation += 1
        handsFree = false
        stopCoaching()
        silence?.cancel()
        speaker.stop()
        ear.stop()
        interim = ""
        phase = .idle
    }

    private func trimMessages() {
        if messages.count > 80 { messages = Array(messages.suffix(80)) }
    }

    private func persist() {
        guard ready else { return }
        Snapshot(name: name, role: role, stance: stance, speed: speed, messages: messages, memories: memories).save()
    }
}
