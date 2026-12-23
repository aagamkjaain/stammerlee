


import SwiftUI
import Speech
import AVFoundation
import Observation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Dial Chat Message
/// A single conversational turn displayed in the Dial Scene transcript list.
public struct DialChatMessage: Identifiable, Equatable {
    public let id: UUID
    public let speaker: String
    public let text: String
    public let isUser: Bool

    public init(id: UUID = UUID(), speaker: String, text: String, isUser: Bool) {
        self.id = id
        self.speaker = speaker
        self.text = text
        self.isUser = isUser
    }
}

// MARK: - Dial Scene Conversation Engine (Apple FoundationModels + Speech + TTS)
/// Coordinates multi-turn phone-call roleplay for Dial Scene.
///
/// Responsibilities:
/// - **LLM Dialogue**: Prewarms and drives an on-device `LanguageModelSession` (with
///   rule-based `dynamicConversationalReply` fallback) and paces calls to wrap up
///   around ~2–2.5 minutes or 6–8 user turns.
/// - **Audio Capture & STT**: Records each user turn to a temporary `.wav` file via
///   `AVAudioEngine` while streaming live transcription through `SFSpeechRecognizer`
///   (falling back to `StutterDetectorClient` Whisper transcription if needed).
/// - **TTS & Ambience**: Speaks bot replies with Kokoro TTS (`StutterDetectorClient.synthesizeSpeech`)
///   and `AVAudioPlayer`, falling back to `AVSpeechSynthesizer`, while looping `ambience.mp3`
///   and ducking its volume whenever the user's microphone is open.
@MainActor
@Observable
public final class DialSceneConversationEngine: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    public var messages: [DialChatMessage] = []
    public var liveTranscript: String = ""
    public var isListening: Bool = false
    public var isBotThinking: Bool = false
    public var isBotSpeaking: Bool = false
    public var isVoiceOutputEnabled: Bool = true
    public var userTurnCount: Int = 0
    public var isConversationEnded: Bool = false
    public var statusHint: String = "Tap the mic and speak naturally"

    private var conversationStartTime: Date?
    private var endConversationTask: Task<Void, Never>?

    public private(set) var currentScenario: String = "Ordering at a Café"
    public private(set) var isIntroMode: Bool = false

    private var _languageModelSession: AnyObject?
    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private var languageModelSession: LanguageModelSession? {
        get { _languageModelSession as? LanguageModelSession }
        set { _languageModelSession = newValue }
    }
    #endif

    private let speechSynthesizer = AVSpeechSynthesizer()
    private var ttsPlayer: AVAudioPlayer?
    private var ttsTask: Task<Void, Never>?
    private var ambiencePlayer: AVAudioPlayer?
    private var currentTurnAudioFile: AVAudioFile?
    private var currentTurnURL: URL?
    public private(set) var recordedTurnURLs: [URL] = []
    private var audioEngine: AVAudioEngine?
    private var hasInstalledTap: Bool = false
    private var speechRecognizer: SFSpeechRecognizer? = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var listeningSetupTask: Task<Void, Never>?
    private var replyTask: Task<Void, Never>?
    private var autoStopSilenceTask: Task<Void, Never>?
    private var lastTranscriptChangeTime: Date = .distantPast
    private var hasDetectedAudioSpeech: Bool = false
    private var lastAudioSpeechTime: Date = .distantPast

    public override init() {
        super.init()
        speechSynthesizer.delegate = self
    }

    public var botSpeakerName: String {
        if isIntroMode { return "Caller" }
        switch currentScenario {
        case "Ordering at a Restaurant": return "Waiter"
        case "Checking into a Hotel": return "Receptionist"
        case "At a Hair Salon": return "Stylist"
        case "At a Grocery Store": return "Staff"
        default: return "Barista"
        }
    }

    // MARK: - Start / Reset Scenario
    /// Resets conversation state, prewarms `LanguageModelSession` with the scenario persona,
    /// starts background `ambience.mp3` (for real calls), and speaks the opening greeting.
    public func startScenario(_ scenario: String, isIntroDemo: Bool = false) {
        stopAllAudio()
        currentScenario = scenario
        isIntroMode = isIntroDemo
        messages.removeAll()
        liveTranscript = ""
        userTurnCount = 0
        isConversationEnded = false
        conversationStartTime = isIntroDemo ? nil : Date()
        isBotThinking = false
        statusHint = "Tap the mic and speak naturally"

        let greeting = Self.initialGreeting(for: scenario, isIntroDemo: isIntroDemo)

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let baseInstructions = Self.systemInstructions(for: scenario, isIntroDemo: isIntroDemo)
            let fullInstructions = """
            \(baseInstructions)
            You already started the call by greeting the user with: "\(greeting)"
            Now respond directly and concisely to whatever the user says next.
            """
            let session = LanguageModelSession(instructions: fullInstructions)
            session.prewarm()
            self.languageModelSession = session
        }
        #endif

        if !isIntroDemo {
            startAmbience(for: scenario)
        }
        isBotThinking = true
        speakBotText(greeting) { [weak self] in
            guard let self else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                self.isBotThinking = false
                self.messages.append(DialChatMessage(speaker: self.botSpeakerName, text: greeting, isUser: false))
                self.statusHint = isIntroDemo ? "Listen to the caller..." : "Tap the mic to reply"
            }
        }
    }

    /// Stops all active audio playback, recording, timers, and speech synthesis,
    /// and deactivates the `AVAudioSession`.
    public func stopAllAudio() {
        listeningSetupTask?.cancel()
        listeningSetupTask = nil
        autoStopSilenceTask?.cancel()
        autoStopSilenceTask = nil
        replyTask?.cancel()
        replyTask = nil
        endConversationTask?.cancel()
        endConversationTask = nil
        ttsTask?.cancel()
        ttsTask = nil
        ttsPlayer?.stop()
        ttsPlayer = nil
        ambiencePlayer?.stop()
        ambiencePlayer = nil
        isListening = false
        stopRecordingCleanup()
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        isBotSpeaking = false
        isBotThinking = false
        deactivateAudioSession()
    }

    /// Releases the record-capable session so other screens (metronome, video) get normal playback routing.
    private func deactivateAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // Nothing to recover from: the session is already inactive.
        }
    }

    // MARK: - Microphone Toggle
    public func toggleMicrophone() {
        if isListening {
            stopListeningAndSend()
        } else {
            guard !isBotThinking else { return }
            startListening()
        }
    }

    /// Opens the microphone for a user turn, interrupts any bot TTS, and ducks `ambiencePlayer`.
    public func startListening() {
        guard !isListening else { return }
        ttsTask?.cancel()
        ttsTask = nil
        ttsPlayer?.stop()
        ttsPlayer = nil
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        isBotSpeaking = false

        liveTranscript = ""
        hasDetectedAudioSpeech = false
        lastTranscriptChangeTime = .distantPast
        lastAudioSpeechTime = .distantPast
        isListening = true
        // Duck background ambience during user speech so mic input stays clear.
        ambiencePlayer?.setVolume(0.025, fadeDuration: 0.25)
        statusHint = "Listening... Speak now, then tap mic to send"

        listeningSetupTask?.cancel()
        listeningSetupTask = Task { @MainActor in
            let authorized = await requestSpeechAndMicPermissions()
            guard !Task.isCancelled, isListening else { return }
            if authorized {
                do {
                    try beginAudioEngineRecording()
                } catch {
                    isListening = false
                    statusHint = "Microphone unavailable—check audio input settings"
                }
            } else {
                isListening = false
                statusHint = "Please enable Microphone permission in Settings"
            }
        }
    }

    /// Starts hands-free listening (used in intro mode) and auto-sends after 1.0 s of silence.
    public func startListeningWithAutoStop() {
        startListening()
        autoStopSilenceTask?.cancel()
        autoStopSilenceTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled && self.isListening {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, self.isListening else { break }
                let hasTranscript = !self.liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let latestSpeech = max(self.lastTranscriptChangeTime, self.lastAudioSpeechTime)
                if (hasTranscript || self.hasDetectedAudioSpeech),
                   Date().timeIntervalSince(latestSpeech) >= 1.0 {
                    self.stopListeningAndSend()
                    break
                }
            }
        }
    }

    /// Stops mic capture, restores ambience volume, flushes final STT text (with Whisper
    /// fallback if `SFSpeechRecognizer` is empty), and dispatches `processUserTurn`.
    public func stopListeningAndSend() {
        guard isListening else { return }
        isListening = false
        // Restore normal background ambience volume once the user finishes speaking.
        ambiencePlayer?.setVolume(0.06, fadeDuration: 0.35)
        listeningSetupTask?.cancel()
        listeningSetupTask = nil
        autoStopSilenceTask?.cancel()
        autoStopSilenceTask = nil

        // Stop audio engine input and signal endAudio so SFSpeechRecognizer flushes final words
        stopAudioInputOnly()
        statusHint = "Processing your speech..."

        replyTask?.cancel()
        replyTask = Task { @MainActor in
            // Wait up to 600ms for SFSpeechRecognizer to deliver final words after endAudio()
            for _ in 0..<12 {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
            }

            var userText = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
            stopRecordingCleanup()
            liveTranscript = ""

            // Fallback: if SFSpeechRecognizer returned nothing, transcribe the recorded turn via stutter_api
            if userText.isEmpty, let lastURL = recordedTurnURLs.last {
                if let result = try? await StutterDetectorClient().analyzeAudio(fileURL: lastURL) {
                    let whisperText = result.transcript.map(\.word).joined(separator: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !whisperText.isEmpty {
                        userText = whisperText
                    }
                }
            }

            if userText.isEmpty && hasDetectedAudioSpeech && isIntroMode {
                userText = "Yes, I'm ready!"
            }

            guard !userText.isEmpty else {
                statusHint = "Didn't catch any speech—tap the mic and speak aloud"
                if isIntroMode {
                    startListeningWithAutoStop()
                }
                return
            }

            await processUserTurn(userText)
        }
    }

    // MARK: - Process Turn with Apple LanguageModelSession
    /// Appends the user's turn, evaluates multi-turn pacing/wrap-up thresholds, generates
    /// the bot reply (FoundationModels or fallback), and speaks it via TTS.
    private func processUserTurn(_ userText: String) async {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) {
            messages.append(DialChatMessage(speaker: "You", text: userText, isUser: true))
            userTurnCount += 1
        }

        withAnimation(.easeInOut(duration: 0.2)) {
            isBotThinking = true
            statusHint = "\(botSpeakerName) is replying..."
        }

        // Multi-turn pacing thresholds:
        // - Wrap up gently around 2 minutes (120 s) or 6+ user turns.
        // - End the call after 2.5 minutes (150 s), 8+ user turns, or an explicit goodbye.
        let elapsed = conversationStartTime.map { Date().timeIntervalSince($0) } ?? 0
        let lowerUser = userText.lowercased()
        let userSignaledGoodbye = userTurnCount >= 2 && (
            lowerUser.contains("goodbye") || lowerUser.contains("bye") || lowerUser.contains("that's all") || lowerUser.contains("thats all") || lowerUser.contains("thank you")
        )
        let shouldEndAfterReply = !isIntroMode && (elapsed >= 150 || userTurnCount >= 8 || userSignaledGoodbye)
        let shouldStartWrappingUp = !isIntroMode && !shouldEndAfterReply && (elapsed >= 120 || userTurnCount >= 6)

        var generatedReply: String?

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if languageModelSession == nil {
                let baseInstructions = Self.systemInstructions(for: currentScenario, isIntroDemo: isIntroMode)
                languageModelSession = LanguageModelSession(instructions: baseInstructions)
            }
            if let session = languageModelSession {
                do {
                    let prompt: String
                    if isIntroMode && userTurnCount >= 2 {
                        prompt = "\(userText)\n(Wrap up this brief intro demo call warmly in one short sentence and say goodbye.)"
                    } else if shouldEndAfterReply {
                        prompt = "\(userText)\n(It is time to end this call smoothly. Respond warmly to what they said, confirm everything, and give a natural polite goodbye so the call can end.)"
                    } else if shouldStartWrappingUp {
                        prompt = "\(userText)\n(We are around 2 minutes into the call. Respond naturally and gently start wrapping up the conversation, e.g. confirming their request and asking if they need anything else before wrapping up.)"
                    } else {
                        prompt = userText
                    }
                    let options = GenerationOptions(
                        temperature: 0.7,
                        maximumResponseTokens: 60
                    )
                    let response = try await session.respond(to: prompt, options: options)
                    let cleaned = Self.cleanModelOutput(response.content, speaker: botSpeakerName)
                    if !cleaned.isEmpty {
                        generatedReply = cleaned
                    }
                } catch {
                    generatedReply = nil
                }
            }
        }
        #endif

        if generatedReply == nil {
            try? await Task.sleep(for: .milliseconds(350))
        }

        guard !Task.isCancelled else { return }

        let finalReply: String
        if let generatedReply {
            finalReply = generatedReply
        } else if shouldEndAfterReply {
            finalReply = "Everything is all set for you—thank you so much for chatting today, and have a wonderful rest of your day! Goodbye!"
        } else {
            finalReply = Self.dynamicConversationalReply(
                for: currentScenario,
                userText: userText,
                turnIndex: userTurnCount,
                isIntroDemo: isIntroMode
            )
        }

        speakBotText(finalReply) { [weak self] in
            guard let self else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                self.isBotThinking = false
                self.messages.append(DialChatMessage(speaker: self.botSpeakerName, text: finalReply, isUser: false))
                self.statusHint = shouldEndAfterReply ? "Call ended — wrapping up..." : "Tap the mic to reply"
            }
            if shouldEndAfterReply {
                self.scheduleSmoothEndAfterSpeech()
            }
        }
    }

    /// Waits for the final goodbye TTS to finish, pauses 0.9 s, then sets `isConversationEnded`.
    private func scheduleSmoothEndAfterSpeech() {
        endConversationTask?.cancel()
        endConversationTask = Task { @MainActor [weak self] in
            // Wait until bot TTS finishes speaking its goodbye, then pause briefly before analysis
            while let self, !Task.isCancelled, self.isBotSpeaking {
                try? await Task.sleep(for: .milliseconds(150))
            }
            try? await Task.sleep(for: .seconds(0.9))
            guard let self, !Task.isCancelled else { return }
            self.isConversationEnded = true
        }
    }

    // MARK: - Speech Recognition & Audio Engine Helpers
    private func requestSpeechAndMicPermissions() async -> Bool {
        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard micGranted else { return false }

        _ = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        return true
    }

    /// Configures `.playAndRecord` with `.mixWithOthers`, installs an `AVAudioEngine` tap
    /// to write the turn WAV and compute RMS dBFS for VAD, and starts `SFSpeechRecognizer`.
    private func beginAudioEngineRecording() throws {
        stopRecordingCleanup()

        if speechRecognizer == nil || !(speechRecognizer?.isAvailable ?? false) {
            let current = SFSpeechRecognizer(locale: Locale.current)
            if let current, current.isAvailable {
                speechRecognizer = current
            } else {
                speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
            }
        }

        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
        try audioSession.setActive(true)

        guard audioSession.isInputAvailable, audioSession.sampleRate > 0 else {
            throw NSError(domain: "DialSceneAudio", code: -2)
        }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let hwFormat = inputNode.inputFormat(forBus: 0)
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        guard hwFormat.sampleRate > 0,
              hwFormat.channelCount > 0,
              recordingFormat.sampleRate > 0,
              recordingFormat.channelCount > 0 else {
            throw NSError(domain: "DialSceneAudio", code: -1)
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(iOS 16.0, *) {
            request.addsPunctuation = true
        }
        self.recognitionRequest = request
        self.audioEngine = engine

        let turnURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dialscene-\(UUID().uuidString).wav")
        let audioFile = try? AVAudioFile(forWriting: turnURL, settings: recordingFormat.settings)
        self.currentTurnAudioFile = audioFile
        self.currentTurnURL = audioFile != nil ? turnURL : nil

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self, weak request, weak audioFile] buffer, _ in
            request?.append(buffer)
            try? audioFile?.write(from: buffer)

            // Compute RMS power in dBFS to detect speech even before STT emits partial text.
            if let channelData = buffer.floatChannelData?[0] {
                let frameLength = Int(buffer.frameLength)
                if frameLength > 0 {
                    var sum: Float = 0
                    for i in 0..<frameLength {
                        let sample = channelData[i]
                        sum += sample * sample
                    }
                    let rms = sqrt(sum / Float(frameLength))
                    let db = 20 * log10(max(rms, 1e-6))
                    if db > -45.0 {
                        Task { @MainActor [weak self] in
                            self?.hasDetectedAudioSpeech = true
                            self?.lastAudioSpeechTime = Date()
                        }
                    }
                }
            }
        }
        self.hasInstalledTap = true

        engine.prepare()
        try engine.start()
        if let ambiencePlayer, !ambiencePlayer.isPlaying {
            ambiencePlayer.play()
        }

        if SFSpeechRecognizer.authorizationStatus() == .authorized,
           let recognizer = speechRecognizer,
           recognizer.isAvailable {
            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, _ in
                guard let self else { return }
                if let result {
                    let transcript = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !transcript.isEmpty {
                        Task { @MainActor in
                            self.liveTranscript = transcript
                            self.lastTranscriptChangeTime = Date()
                        }
                    }
                }
            }
        }
    }

    private func stopAudioInputOnly() {
        if let engine = audioEngine {
            if engine.isRunning {
                engine.stop()
            }
            if hasInstalledTap {
                engine.inputNode.removeTap(onBus: 0)
                hasInstalledTap = false
            }
        }
        audioEngine = nil
        hasInstalledTap = false
        currentTurnAudioFile = nil
        if let url = currentTurnURL {
            recordedTurnURLs.append(url)
            currentTurnURL = nil
        }
        recognitionRequest?.endAudio()
    }

    private func stopRecordingCleanup() {
        stopAudioInputOnly()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    // MARK: - Scenario Background Ambience (Bundled ambience.mp3)
    /// Starts looping `ambience.mp3` at low volume (`0.06`, ducked to `0.025` while listening).
    private func startAmbience(for scenario: String) {
        ambiencePlayer?.stop()
        ambiencePlayer = nil

        guard let localURL = Bundle.main.url(forResource: "ambience", withExtension: "mp3") else {
            return
        }
        do {
            configurePlaybackAudioSession()
            let player = try AVAudioPlayer(contentsOf: localURL)
            player.numberOfLoops = -1
            player.volume = isListening ? 0.025 : 0.06
            player.prepareToPlay()
            player.play()
            ambiencePlayer = player
        } catch {
            // Non-critical: call continues cleanly without background ambience
        }
    }

    // MARK: - Bot Text-to-Speech (Kokoro TTS primary, AVSpeechSynthesizer fallback)
    /// Synthesizes `text` via Kokoro TTS (`StutterDetectorClient`), falling back to
    /// `AVSpeechSynthesizer` on error, and invokes `onReadyToShow` as playback begins.
    private func speakBotText(_ text: String, onReadyToShow: (@MainActor () -> Void)? = nil) {
        guard isVoiceOutputEnabled else {
            onReadyToShow?()
            return
        }
        ttsTask?.cancel()
        ttsTask = nil
        ttsPlayer?.stop()
        ttsPlayer = nil
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }

        // Strip emojis so TTS doesn't read emoji names out loud
        let spokenString = text.unicodeScalars
            .filter { !$0.properties.isEmojiPresentation }
            .map(String.init)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !spokenString.isEmpty else {
            onReadyToShow?()
            return
        }

        isBotSpeaking = true
        ttsTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let wavData = try await StutterDetectorClient().synthesizeSpeech(text: spokenString)
                guard !Task.isCancelled, self.isVoiceOutputEnabled else {
                    self.isBotSpeaking = false
                    onReadyToShow?()
                    return
                }
                self.configurePlaybackAudioSession()
                let player = try AVAudioPlayer(data: wavData)
                player.delegate = self
                player.prepareToPlay()
                self.ttsPlayer = player
                if player.play() {
                    onReadyToShow?()
                } else {
                    self.speakWithAppleFallback(spokenString)
                    onReadyToShow?()
                }
            } catch {
                guard !Task.isCancelled, self.isVoiceOutputEnabled else {
                    self.isBotSpeaking = false
                    onReadyToShow?()
                    return
                }
                self.speakWithAppleFallback(spokenString)
                onReadyToShow?()
            }
        }
    }

    private func configurePlaybackAudioSession() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
            try audioSession.setActive(true)
        } catch {
            // Continue silently if audio session fails
        }
    }

    /// Plays `spokenString` using the highest-quality available `en-US` Apple TTS voice.
    private func speakWithAppleFallback(_ spokenString: String) {
        configurePlaybackAudioSession()
        let utterance = AVSpeechUtterance(string: spokenString)
        let enVoices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en-US") }
        utterance.voice = enVoices.first(where: { $0.quality == .premium })
            ?? enVoices.first(where: { $0.quality == .enhanced })
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.50
        utterance.pitchMultiplier = 1.02
        utterance.postUtteranceDelay = 0.05

        isBotSpeaking = true
        speechSynthesizer.speak(utterance)
    }

    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isBotSpeaking = false
            self.ttsPlayer = nil
        }
    }

    nonisolated public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            self.isBotSpeaking = false
            self.ttsPlayer = nil
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isBotSpeaking = false
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isBotSpeaking = false
        }
    }

    // MARK: - Prompt & Persona Instructions for Apple LanguageModelSession
    private static func systemInstructions(for scenario: String, isIntroDemo: Bool) -> String {
        if isIntroDemo {
            return """
            You are a warm, friendly practice partner on a brief introductory phone call inside a speech fluency app.
            Rules:
            - Keep your reply VERY concise, natural, and spoken: 1 short sentence (maximum 16 words).
            - Sound encouraging, casual, and human, like a real phone call.
            - Never use markdown, bullet points, asterisks, stage directions, or quotation marks.
            - Never mention stuttering or critique the user's speech.
            """
        }

        switch scenario {
        case "Ordering at a Restaurant":
            return """
            You are a warm, polite waiter taking a customer's order at a casual restaurant.
            Rules:
            - Keep every reply VERY concise and realistic: 1 to 2 short spoken sentences (maximum 20 words).
            - Respond directly to what the customer says or orders, and ask one natural follow-up question (like drink preference, side dish, or if they want anything else).
            - If the customer says that's all, thank you, or goodbye, confirm their order warmly and wrap up.
            - Never use bullet points, markdown, emojis, stage directions, or quotation marks.
            - Never comment on speech fluency or repetitions.
            """
        case "Checking into a Hotel":
            return """
            You are a friendly, efficient front-desk receptionist checking a guest into a hotel.
            Rules:
            - Keep every reply VERY concise and realistic: 1 to 2 short spoken sentences (maximum 20 words).
            - Guide the check-in naturally one step at a time (reservation name, number of nights, bed/floor preference, breakfast hours).
            - If the guest says thank you or finishes, wish them a wonderful stay.
            - Never use bullet points, markdown, emojis, stage directions, or quotation marks.
            - Never comment on speech fluency or repetitions.
            """
        case "At a Hair Salon":
            return """
            You are a friendly hair stylist consulting with a client at the salon chair.
            Rules:
            - Keep every reply VERY concise and realistic: 1 to 2 short spoken sentences (maximum 20 words).
            - Ask one simple question at a time (what style or trim they'd like, how much length to take off, wash or styling preference).
            - When the client confirms everything or says thank you, respond warmly that you'll get started right away.
            - Never use bullet points, markdown, emojis, stage directions, or quotation marks.
            - Never comment on speech fluency or repetitions.
            """
        case "At a Grocery Store":
            return """
            You are a helpful grocery store staff member assisting a customer looking for items.
            Rules:
            - Keep every reply VERY concise and realistic: 1 to 2 short spoken sentences (maximum 20 words).
            - Give a natural aisle number or section location for whatever item the customer asks for, then ask if they need help finding anything else.
            - If the customer says that's all or thank you, wish them a great day.
            - Never use bullet points, markdown, emojis, stage directions, or quotation marks.
            - Never comment on speech fluency or repetitions.
            """
        default: // Ordering at a Café
            return """
            You are a friendly, natural barista taking a customer's order at a neighborhood café.
            Rules:
            - Keep every reply VERY concise and realistic: 1 to 2 short spoken sentences (maximum 20 words).
            - Respond directly to the customer's drink or food order and ask one simple follow-up question (size, hot or iced, milk choice, or if they'd like anything else).
            - If the customer says that's all, no thanks, or thank you, confirm the order warmly and wrap up.
            - Never use bullet points, markdown, emojis, stage directions, or quotation marks.
            - Never comment on speech fluency or repetitions.
            """
        }
    }

    private static func cleanModelOutput(_ raw: String, speaker: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let prefixes = ["\(speaker):", "Assistant:", "Bot:", "Caller:", "Barista:", "Waiter:", "Receptionist:", "Stylist:", "Staff:"]
        for prefix in prefixes {
            if text.lowercased().hasPrefix(prefix.lowercased()) {
                text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if text.hasPrefix("\"") && text.hasSuffix("\"") && text.count >= 2 {
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private static func initialGreeting(for scenario: String, isIntroDemo: Bool) -> String {
        if isIntroDemo {
            return "Welcome to Dial Scene! You'll practice real-life phone calls with me at your own pace. Are you ready and excited to begin?"
        }
        switch scenario {
        case "Ordering at a Restaurant":
            return "Welcome in! Are you ready to order, or can I start you off with a drink?"
        case "Checking into a Hotel":
            return "Good evening! Welcome to the hotel—do you have a reservation with us?"
        case "At a Hair Salon":
            return "Hi there! Good to see you—what are we doing with your hair today?"
        case "At a Grocery Store":
            return "Hello! Can I help you find something in the store today?"
        default: // Ordering at a Café
            return "Hi there! Welcome in—what can I get started for you today?"
        }
    }

    /// Extracts key spoken subject from the user's actual utterance so replies directly reflect what they said.
    private static func extractKeyPhrase(from userText: String, stopWords: Set<String>) -> String? {
        let tokens = userText
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopWords.contains($0) }
        guard !tokens.isEmpty else { return nil }
        return tokens.suffix(2).joined(separator: " ")
    }

    /// Dynamic, context-aware reply used only if Apple FoundationModels assets are unavailable on Simulator.
    private static func dynamicConversationalReply(
        for scenario: String,
        userText: String,
        turnIndex: Int,
        isIntroDemo: Bool
    ) -> String {
        let lower = userText.lowercased()
        let commonStopWords: Set<String> = [
            "the", "and", "for", "with", "can", "could", "would", "like", "have", "get",
            "please", "yes", "yeah", "sure", "hey", "hello", "want", "need", "some",
            "just", "thank", "thanks", "you", "are", "how", "doing", "good", "great",
            "well", "fine", "today", "there", "where", "find", "looking", "about", "that"
        ]
        let keyItem = extractKeyPhrase(from: userText, stopWords: commonStopWords)

        if isIntroDemo {
            if turnIndex >= 2 {
                return "Awesome! Let's jump right into your real calls—talk soon, bye! 👋"
            }
            if lower.contains("how are you") || lower.contains("and you") {
                return "I'm doing great, thanks for asking! Ready to try a quick practice call?"
            }
            return "Glad to hear that! Are you ready to try a quick practice call together?"
        }

        let isClosing = lower.contains("that's all") || lower.contains("thats all") ||
            lower.contains("nothing else") || lower.contains("no thanks") ||
            lower.contains("no, thank") || lower.contains("all set") ||
            lower.contains("bye") || lower.contains("check please") ||
            (turnIndex >= 3 && (lower.contains("thank") || lower.contains("no")))

        switch scenario {
        case "Ordering at a Restaurant":
            if isClosing {
                return "Perfect, I'll put your order right in with the kitchen. Enjoy your meal!"
            }
            if lower.contains("recommend") || lower.contains("special") || lower.contains("menu") {
                return "Our grilled salmon and truffle pasta are both wonderful tonight. Which one sounds better to you?"
            }
            if lower.contains("water") || lower.contains("tea") || lower.contains("soda") || lower.contains("juice") || lower.contains("coke") || lower.contains("lemonade") || lower.contains("coffee") {
                if let item = keyItem {
                    return "I'll bring your \(item) right out. Are you ready to order your main course, or would you like an appetizer?"
                }
                return "I'll bring that drink right out! What can I get started for your meal?"
            }
            if let item = keyItem {
                if turnIndex == 1 {
                    return "One \(item), great choice! What would you like to drink with that?"
                }
                return "Got it, I've added \(item) to your order. Would you like anything else today?"
            }
            return "Sounds delicious! Can I get you a drink or a side dish to go with that?"

        case "Checking into a Hotel":
            if isClosing {
                return "You're all checked in! Here is your room key—have a wonderful stay with us."
            }
            if lower.contains("breakfast") || lower.contains("wifi") || lower.contains("pool") || lower.contains("checkout") {
                return "Breakfast is served from 7 to 10 AM in the lobby, and Wi-Fi is complimentary. Anything else I can help with?"
            }
            if lower.contains("night") || lower.contains("two") || lower.contains("three") || lower.contains("one") {
                return "Perfect, I have your stay confirmed. Would you prefer a room on a higher floor or closer to the elevator?"
            }
            if let item = keyItem {
                return "Thanks! I found the reservation under \(item.capitalized). How many nights are you staying with us?"
            }
            return "I have your reservation pulled up right here. Would you prefer a king bed or two queen beds?"

        case "At a Hair Salon":
            if isClosing {
                return "Awesome, let's head right over to the chair and get started!"
            }
            if lower.contains("inch") || lower.contains("short") || lower.contains("fade") || lower.contains("layer") {
                return "Got it, that length will look really sharp. Would you like a quick shampoo and wash first?"
            }
            if let item = keyItem {
                return "We can definitely do a \(item) for you today! How much length would you like me to take off?"
            }
            return "Sure thing! How much length would you like taken off today?"

        case "At a Grocery Store":
            if isClosing {
                return "Happy to help! Let me know if you need anything else—have a great day!"
            }
            if let item = keyItem {
                if lower.contains("fresh") || lower.contains("bread") || lower.contains("cake") {
                    return "Our \(item) is fresh in the bakery section at the back right. Anything else on your list?"
                }
                return "You'll find the \(item) over in aisle three on the left side. Can I help you find anything else?"
            }
            return "That's right over in aisle four halfway down. Is there anything else you're looking for today?"

        default: // Ordering at a Café
            if isClosing {
                return "Awesome, I'll have your order right out at the counter. Have a great day!"
            }
            if lower.contains("recommend") || lower.contains("popular") || lower.contains("favorite") {
                return "Our iced vanilla oat latte and warm almond croissant are super popular! Would you like to try one?"
            }
            if lower.contains("oat") || lower.contains("almond") || lower.contains("whole") || lower.contains("soy") || lower.contains("skim") {
                if let item = keyItem {
                    return "Got it, \(item) it is! Would you like any pastry or snack with your drink today?"
                }
                return "Got that milk preference noted! Would you like anything to eat with your drink?"
            }
            if lower.contains("small") || lower.contains("medium") || lower.contains("large") || lower.contains("hot") || lower.contains("iced") {
                if let item = keyItem {
                    return "Sure thing, one \(item)! Do you have a milk preference—whole, oat, or almond?"
                }
                return "You got it! Any milk preference or flavor shot in that?"
            }
            if let item = keyItem {
                return "One \(item) coming up! Would you like that hot or iced, and what size?"
            }
            return "Sure thing! What size would you like, and would you prefer it hot or iced?"
        }
    }
}

// MARK: - Dial Scene Interactive Cloud Experience
// 4-Step Animated Flow with Cloud Transitions, Interactive Conversation & Confetti:
// 1. "Let's start with Dial Scene" with lowered cloud landscape, instruction pill & glass button
// 2. "Quick Demo" explaining back-and-forth call simulation
// 3. Simulated phone conversation: Bot says "Hi, how are you?" -> user speaks -> bot speaks -> user speaks -> bot says "bye bye"
// 4. "Well done!" celebration with Confetti explosion and 3-4s gap before real practice

/// Discrete steps in the four-screen Dial Scene onboarding flow.
public enum DialSceneFlowStep: Int, CaseIterable {
    /// Welcome screen introducing Dial Scene.
    case intro = 1
    /// Quick explanation of the simulated phone-call format.
    case encouragement = 2
    /// Hands-free interactive demo call with `DialSceneConversationEngine`.
    case conversation = 3
    /// Celebration screen with confetti that transitions into scenario selection.
    case wellDone = 4
}

/// Four-step animated onboarding experience for Dial Scene.
///
/// Runs a brief hands-free demo call using `DialSceneConversationEngine` before
/// handing off to `DialSceneView`'s scenario picker.
public struct DialSceneIntroView: View {
    @Bindable public var state: AppState
    public var onBack: (() -> Void)? = nil
    public var onContinue: (() -> Void)? = nil

    @State private var step: DialSceneFlowStep = .intro
    @State private var introEngine = DialSceneConversationEngine()
    @State private var floatAnim: Bool = false
    @State private var confettiCounter: Int = 0
    @State private var wellDoneBurst: Bool = false
    @State private var hasRedirected: Bool = false

    // Pure yellow palette for ConfettiSwiftUI celebration particles
    private let yellowConfettiColors: [Color] = [
        Color.yellow,
        Color(red: 255 / 255, green: 215 / 255, blue: 0 / 255),    // Bright Gold
        Color(red: 255 / 255, green: 238 / 255, blue: 88 / 255),   // Radiant Sunshine Yellow
        Color(red: 255 / 255, green: 249 / 255, blue: 196 / 255),  // Soft Pastel Yellow
        Color(red: 255 / 255, green: 179 / 255, blue: 0 / 255)     // Warm Amber Gold
    ]

    public init(
        state: AppState,
        onBack: (() -> Void)? = nil,
        onContinue: (() -> Void)? = nil
    ) {
        self.state = state
        self.onBack = onBack
        self.onContinue = onContinue
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Midnight Sky Background (#0A0D1F)
                Color(red: 10 / 255, green: 13 / 255, blue: 31 / 255)
                    .ignoresSafeArea()

                // Twinkling Starfield & Motes Layer
                twinklingStarsLayer(w: w, h: h)
                    .allowsHitTesting(false)

                // Animated Clouds Layer
                cloudsLayer(w: w, h: h)
                    .allowsHitTesting(false)

                // Subtle Yellow Confetti Effect using ConfettiSwiftUI (Step 4: Well done!)
                Color.clear
                    .frame(width: 1, height: 1)
                    .confettiCannon(
                        counter: $confettiCounter,
                        num: 26,
                        confettis: [
                            .shape(.circle),
                            .shape(.triangle),
                            .shape(.square)
                        ],
                        colors: yellowConfettiColors,
                        confettiSize: 7.5,
                        rainHeight: 480.0,
                        opacity: 0.85,
                        openingAngle: .degrees(0),
                        closingAngle: .degrees(360),
                        radius: 200.0
                    )
                    .position(x: w * 0.5, y: h * 0.44)
                    .allowsHitTesting(false)
                    .zIndex(10)

                // Foreground Content for Active Step
                VStack(spacing: 0) {
                    // Top Navigation Bar
                    topBar
                        .padding(.horizontal, 24)
                        .padding(.top, 14)

                    Spacer(minLength: 0)

                    // Step Content
                    Group {
                        switch step {
                        case .intro:
                            introContent(w: w, h: h)
                        case .encouragement:
                            encouragementContent(w: w, h: h)
                        case .conversation:
                            conversationContent(w: w, h: h)
                        case .wellDone:
                            wellDoneContent(w: w, h: h)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))

                    Spacer(minLength: 0)
                }
                .zIndex(20)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                floatAnim = true
            }
        }
        .onDisappear {
            introEngine.stopAllAudio()
        }
    }

    // MARK: - Top Navigation Bar
    private var topBar: some View {
        HStack {
            if step != .wellDone {
                BackNavButton {
                    introEngine.stopAllAudio()
                    state.navigate(to: .homeDashboard, forward: false)
                }
            }
            Spacer()
            GlassCloseButton {
                introEngine.stopAllAudio()
                redirectToRealPractice()
            }
        }
    }

    // MARK: - Step 1: Intro Screen
    // MARK: - Step 1: Intro Screen (Text near middle, cloud lowered & glass button)
    private func introContent(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer()

            // Heading positioned near the middle of the screen
            VStack(spacing: 8) {
                Text("Let's start with")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("Dial Scene")
                    .font(.system(size: 33, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, h * 0.12)

            Spacer()

            // CTA Button
            VStack(spacing: 16) {
                // Purple Glass Effect CTA Button
                GlassActionButton(title: "Begin") {
                    goToStep(.encouragement)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
    }

    // MARK: - Step 2: Encouragement Screen
    private func encouragementContent(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 16) {
            Spacer()

                TwinklingStarView(assetName: "Sparkle-2", size: 28, delay: 0.1, duration: 1.0)
            

            Text("Let's understand how Dial\nScene works")
                .font(.system(size: 21, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            Text("The caller will speak to you,\nand you reply just like a conversation")
                .font(.system(size: 15, weight: .regular, design: .rounded))
                .foregroundStyle(Color(red: 195 / 255, green: 185 / 255, blue: 230 / 255))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            goToStep(.conversation)
        }
    }

    // MARK: - Step 3: Interactive Intro Demo (Hands-Free: Bot Explains & Listens Automatically)
    private func conversationContent(w: CGFloat, h: CGFloat) -> some View {
        let isDemoFinished = introEngine.userTurnCount >= 1 && !introEngine.isBotThinking && !introEngine.isListening && !introEngine.isBotSpeaking
        let hasPermissionIssue = introEngine.statusHint.contains("Settings") || introEngine.statusHint.contains("Microphone unavailable")

        return VStack(spacing: 0) {
            Spacer()

            // Chat Messages Floating Directly on Scene
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(introEngine.messages) { msg in
                            chatBubble(text: msg.text, isUser: msg.isUser)
                                .transition(.scale.combined(with: .opacity))
                                .id(msg.id)
                        }

                        if introEngine.isListening {
                            chatBubble(
                                text: introEngine.liveTranscript.isEmpty ? "Listening... say yes when you're ready" : introEngine.liveTranscript,
                                isUser: true
                            )
                            .opacity(0.88)
                            .id("intro-live-transcript")
                        }

                        if introEngine.isBotThinking {
                            chatBubble(text: "Caller is replying...", isUser: false)
                                .opacity(0.75)
                                .id("intro-bot-thinking")
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 8)
                    .padding(.bottom, 16)
                }
                .frame(maxHeight: min(340, h * 0.44))
                .onChange(of: introEngine.messages.count) { _, _ in
                    if let lastId = introEngine.messages.last?.id {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: introEngine.liveTranscript) { _, _ in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo("intro-live-transcript", anchor: .bottom)
                    }
                }
            }

            Spacer()

            VStack(spacing: 14) {
                UniversalMicrophoneButton(
                    isListening: introEngine.isListening,
                    disabled: introEngine.isBotThinking || introEngine.isBotSpeaking
                ) {
                    introEngine.toggleMicrophone()
                }

                if hasPermissionIssue {
                    GlassActionButton(title: "Continue") {
                        introEngine.stopAllAudio()
                        goToStep(.wellDone)
                    }
                    .padding(.horizontal, 24)
                }

                Text(micPromptText)
                    .font(.system(size: 14, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(red: 195 / 255, green: 190 / 255, blue: 220 / 255))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .padding(.bottom, 48)
        }
        .onAppear {
            introEngine.startScenario("Quick Demo", isIntroDemo: true)
            if !introEngine.isVoiceOutputEnabled {
                introEngine.startListeningWithAutoStop()
            }
        }
        // Automatically open the hands-free mic once the caller finishes the opening greeting.
        .onChange(of: introEngine.isBotSpeaking) { wasSpeaking, isSpeaking in
            if wasSpeaking && !isSpeaking && introEngine.userTurnCount == 0 && !introEngine.isListening && !introEngine.isBotThinking {
                introEngine.startListeningWithAutoStop()
            }
        }
        .onChange(of: isDemoFinished) { _, finished in
            if finished {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    introEngine.stopAllAudio()
                    goToStep(.wellDone)
                }
            }
        }
        .onDisappear {
            introEngine.stopAllAudio()
        }
    }

    private var micPromptText: String {
        if introEngine.isBotSpeaking {
            return "Listen to the caller..."
        } else if introEngine.isListening {
            return "Mic is open — say yes when you're ready"
        } else if introEngine.isBotThinking {
            return "Caller is replying..."
        } else if introEngine.statusHint.contains("Didn't catch") {
            return "Didn't catch that — say yes when you're ready"
        } else if introEngine.statusHint.contains("Microphone") || introEngine.statusHint.contains("Settings") {
            return introEngine.statusHint
        } else {
            return "Starting conversation..."
        }
    }

    private func chatBubble(text: String, isUser: Bool) -> some View {
        HStack {
            if isUser { Spacer(minLength: 40) }

            Text(text)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            isUser
                                ? LinearGradient(
                                    colors: [
                                        Color(red: 145 / 255, green: 110 / 255, blue: 250 / 255),
                                        StamerleeTheme.primaryBlueDark
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                : LinearGradient(
                                    colors: [
                                        Color(red: 45 / 255, green: 40 / 255, blue: 80 / 255).opacity(0.95),
                                        Color(red: 35 / 255, green: 30 / 255, blue: 65 / 255).opacity(0.95)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(isUser ? 0.35 : 0.18), lineWidth: 1)
                        )
                )
                .shadow(color: Color.black.opacity(0.25), radius: 6, x: 0, y: 3)

            if !isUser { Spacer(minLength: 40) }
        }
    }

    // MARK: - Step 4: Well Done! Screen with Confetti & Direct Redirection
    private func wellDoneContent(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer()

            ZStack {
                VStack(spacing: 12) {
                    // Celebration Sparkle Asset
                    assetImage("celebration")
                        .frame(width: 68, height: 62)
                        .scaleEffect(wellDoneBurst ? 1.0 : 0.3)
                        .opacity(wellDoneBurst ? 1.0 : 0.0)
                        .shadow(color: Color(red: 255 / 255, green: 215 / 255, blue: 100 / 255).opacity(0.6), radius: 12)

                    // Bold "Well done!" Headline
                    Text("Well done!")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("Let's start practicing")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(red: 195 / 255, green: 185 / 255, blue: 230 / 255))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }

                // Decorative Accent Motes & Stars
                assetImage("Sparkle")
                    .frame(width: 22, height: 22)
                    .offset(x: -w * 0.32, y: -8)

                Circle()
                    .stroke(Color(red: 90 / 255, green: 210 / 255, blue: 255 / 255), lineWidth: 2)
                    .frame(width: 8, height: 8)
                    .offset(x: -w * 0.34, y: 24)

                Circle()
                    .stroke(Color(red: 90 / 255, green: 210 / 255, blue: 255 / 255), lineWidth: 2)
                    .frame(width: 8, height: 8)
                    .offset(x: w * 0.33, y: -18)

                assetImage("Sparkle")
                    .frame(width: 20, height: 20)
                    .offset(x: w * 0.31, y: 16)

                Circle()
                    .fill(Color(red: 120 / 255, green: 215 / 255, blue: 255 / 255))
                    .frame(width: 4.5, height: 4.5)
                    .offset(x: w * 0.26, y: 44)
            }

            Spacer()

            // Glass Action Button to proceed immediately
            GlassActionButton(title: "Continue") {
                redirectToRealPractice()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            redirectToRealPractice()
        }
        .onAppear {
            confettiCounter += 1
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
                wellDoneBurst = true
            }
        }
    }

    private func redirectToRealPractice() {
        // Only ever redirect once (tap and auto-timer could both fire)
        guard !hasRedirected else { return }
        hasRedirected = true
        state.hasSeenDialSceneIntro = true
        if let onContinue {
            onContinue()
        } else {
            state.navigate(to: .dialScene)
        }
    }

    // MARK: - Animated Clouds Layer (Edge-to-Edge with Lowered Screen 1 Cloud)
    @ViewBuilder
    private func cloudsLayer(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            // 1. Top-Left Floating Cloud (Hugging left edge cleanly)
            assetImage(step == .encouragement ? "Drifting cloud" : "Cloud-2")
                .scaledToFit()
                .frame(width: step == .encouragement ? 150 : 140)
                .position(topLeftCloudPosition(w: w, h: h))
                .offset(y: floatAnim ? -4 : 4)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 2. Top-Right Floating Cloud (Hugging right edge cleanly)
            assetImage("Cloud")
                .scaledToFit()
                .frame(width: 140)
                .position(topRightCloudPosition(w: w, h: h))
                .opacity(step == .encouragement ? 0.0 : 1.0)
                .offset(y: floatAnim ? 3 : -3)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 3. Mid-Right Drifting Cloud (Offsets 18px transparent margin)
            assetImage("Drifting cloud-3")
                .scaledToFit()
                .frame(width: 115)
                .position(midRightCloudPosition(w: w, h: h))
                .opacity((step == .intro || step == .encouragement || step == .conversation) ? 1.0 : 0.0)
                .offset(y: floatAnim ? -5 : 5)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 4. Bottom-Left Drifting Cloud (Bleeds off left edge)
            assetImage("Drifting cloud-2")
                .scaledToFit()
                .frame(width: 142)
                .position(x: w * 0.10, y: step == .wellDone ? h * 0.88 : (step == .encouragement ? h * 0.90 : h * 1.25))
                .opacity((step == .intro || step == .conversation) ? 0.0 : 1.0)
                .offset(y: floatAnim ? 4 : -4)
                .animation(.spring(response: 0.75, dampingFraction: 0.8), value: step)

            // 5. Cloud Landscape Bank
            assetImage("Cloud landscape")
                .scaledToFill()
                .frame(width: w * 1.08)
                .position(x: w * 0.5, y: h + 350)
                .opacity(0.0)
                .animation(.spring(response: 0.82, dampingFraction: 0.82), value: step)

            // 6. Bottom Billowing Cloud Bank 1 (Screen 1, Screen 3 & Screen 4: Hugs bottom-right edge)
            assetImage("Cloud bank")
                .scaledToFit()
                .frame(width: w * 0.70)
                .position(bottomBankRightPosition(w: w, h: h))
                .opacity((step == .intro || step == .conversation || step == .wellDone) ? 1.0 : 0.0)
                .offset(y: floatAnim ? -3 : 3)
                .animation(.spring(response: 0.8, dampingFraction: 0.8), value: step)

            // 7. Bottom Billowing Cloud Bank 2 (Screen 1, Screen 3 & Screen 4: Hugs bottom-left edge)
            assetImage("Cloud bank-2")
                .scaledToFit()
                .frame(width: w * 0.66)
                .position(bottomBankLeftPosition(w: w, h: h))
                .opacity((step == .intro || step == .conversation || step == .wellDone) ? 1.0 : 0.0)
                .offset(y: floatAnim ? 3 : -3)
                .animation(.spring(response: 0.8, dampingFraction: 0.8), value: step)
        }
        .allowsHitTesting(false)
    }

    // Dynamic Cloud Positions for each step
    private func topLeftCloudPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .conversation: return CGPoint(x: w * 0.06, y: h * 0.08)
        case .encouragement: return CGPoint(x: w * 0.06, y: h * 0.08)
        case .wellDone: return CGPoint(x: w * -0.06, y: h * 0.08)
        }
    }

    private func topRightCloudPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .conversation: return CGPoint(x: w * 0.94, y: h * 0.18)
        case .encouragement: return CGPoint(x: w * 1.15, y: h * 0.065)
        case .wellDone: return CGPoint(x: w * 1.06, y: h * 0.10)
        }
    }

    private func midRightCloudPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .conversation: return CGPoint(x: w * 1.08, y: h * 0.26)
        case .encouragement: return CGPoint(x: w * 0.96, y: h * 0.28)
        case .wellDone: return CGPoint(x: w * 1.25, y: h * 0.30)
        }
    }

    private func bottomBankLeftPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .conversation: return CGPoint(x: w * 0.20, y: h * 0.88)
        case .encouragement: return CGPoint(x: w * 0.1, y: h * 1.25)
        case .wellDone: return CGPoint(x: w * 0.05, y: h * 0.88)
        }
    }

    private func bottomBankRightPosition(w: CGFloat, h: CGFloat) -> CGPoint {
        switch step {
        case .intro, .conversation: return CGPoint(x: w * 0.82, y: h * 0.86)
        case .encouragement: return CGPoint(x: w * 0.9, y: h * 1.25)
        case .wellDone: return CGPoint(x: w * 0.95, y: h * 0.86)
        }
    }

    // MARK: - Natural Twinkling Stars & Motes Layer
    @ViewBuilder
    private func twinklingStarsLayer(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            TwinklingStarView(assetName: "Sparkle", size: 28, delay: 0.0, duration: 1.1)
                .position(x: w * 0.32, y: h * 0.07)

            if step != .intro && step != .wellDone {
                TwinklingStarView(assetName: "Sparkle", size: 24, delay: 0.4, duration: 1.35)
                    .position(x: w * 0.74, y: h * 0.14)

                TwinklingStarView(assetName: "Floating mote", size: 10, delay: 0.2, duration: 0.95)
                    .position(x: w * 0.18, y: h * 0.58)

                TwinklingStarView(assetName: "Sparkle-2", size: 26, delay: 0.6, duration: 1.2)
                    .position(x: w * 0.84, y: h * 0.62)

                TwinklingStarView(assetName: "Floating mote", size: 10, delay: 0.8, duration: 1.4)
                    .position(x: w * 0.35, y: h * 0.68)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Asset Image Loader Helper
    @ViewBuilder
    private func assetImage(_ name: String) -> some View {
        if let uiImage = UIImage(named: name) ?? UIImage(contentsOfFile: Bundle.main.path(forResource: name, ofType: "png") ?? "") {
            Image(uiImage: uiImage)
                .resizable()
        } else {
            Image(name)
                .resizable()
        }
    }

    // MARK: - Step Helpers
    private func goToStep(_ next: DialSceneFlowStep) {
        withAnimation(.spring(response: 0.72, dampingFraction: 0.8)) {
            step = next
        }
        if next == .wellDone {
            confettiCounter += 1
        }
    }
}

// MARK: - Dial Scene
/// Multi-turn phone-call roleplay exercise with scenario selection, live speech/LLM
/// conversation, Kokoro TTS + ambience ducking, and post-call stutter analysis.
public struct DialSceneView: View {
    @Bindable public var state: AppState

    @State private var selectedScenario = "Ordering at a Café"
    @State private var stage: Stage
    @State private var engine = DialSceneConversationEngine()
    @State private var isAnalyzingSpeech = false
    @State private var computedScoreText: String?
    @State private var speechAnalysisSubtitle: String?
    @State private var detectedWordsInSession: [String] = []

    private enum Stage {
        case intro
        case scenarios
        case conversation
        case analysis
    }

    private let scenarios = [
        ("Ordering at a Café", "Practice placing your order.", "cup.and.saucer.fill"),
        ("Ordering at a Restaurant", "Practice ordering a meal.", "fork.knife"),
        ("Checking into a Hotel", "Build confidence checking in.", "building.2.fill"),
        ("At a Hair Salon", "Practice common salon phrases.", "scissors"),
        ("At a Grocery Store", "Practice asking for items.", "basket.fill")
    ]

    public init(state: AppState) {
        self.state = state
        _stage = State(initialValue: state.hasSeenDialSceneIntro ? .scenarios : .intro)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            StamerleeTheme.backgroundDark.ignoresSafeArea()

            BackgroundImagesDecorationView()

            switch stage {
            case .intro:
                DialSceneIntroView(
                    state: state,
                    onBack: {
                        state.navigate(to: .homeDashboard, forward: false)
                    },
                    onContinue: {
                        // Ignore stray/late calls once we've left the intro
                        guard stage == .intro else { return }
                        state.hasSeenDialSceneIntro = true
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                            stage = .scenarios
                        }
                    }
                )
            case .scenarios:
                scenarioView
            case .conversation:
                ExerciseWithCountdown {
                    conversationView
                }
            case .analysis:
                analysisView
            }
        }
    }

    private var header: some View {
        HStack {
            BackNavButton {
                engine.stopAllAudio()
                if stage == .conversation {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        stage = .scenarios
                    }
                } else {
                    state.navigate(to: .homeDashboard, forward: false)
                }
            }
            Spacer()
            if stage == .conversation {
                Button {
                    engine.isVoiceOutputEnabled.toggle()
                    if !engine.isVoiceOutputEnabled {
                        engine.stopAllAudio()
                    }
                } label: {
                    Image(systemName: engine.isVoiceOutputEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(engine.isVoiceOutputEnabled ? "Mute caller voice" : "Unmute caller voice")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
    }

    private var scenarioView: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Text("Dial Scene")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.top, 22)
            Text("Practice real life conversations through\ninteractive scenarios.")
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 24)

            ScrollView {
                VStack(spacing: 16) {
                    ForEach(scenarios, id: \.0) { scenario in
                        Button {
                            selectedScenario = scenario.0
                            withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) {
                                stage = .conversation
                            }
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: scenario.2)
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 38)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(scenario.0)
                                        .font(.system(size: 16, weight: .bold, design: .rounded))
                                    Text(scenario.1)
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(StamerleeTheme.textSecondaryDark)
                                }
                                .foregroundStyle(.white)
                                Spacer()
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 38, height: 38)
                                    .background(Color(red: 73 / 255, green: 65 / 255, blue: 174 / 255))
                                    .clipShape(Circle())
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 72)
                            .background(Color.white.opacity(0.07))
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08)))
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                        .buttonStyle(.haptic)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            Spacer()
        }
    }

    private var conversationView: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            VStack(alignment: .leading, spacing: 4) {
                Text(selectedScenario)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                HStack(spacing: 6) {
                    Circle()
                        .fill(engine.isListening ? Color.green : (engine.isBotSpeaking ? StamerleeTheme.primaryBlue : Color.white.opacity(0.45)))
                        .frame(width: 7, height: 7)
                    Text(engine.statusHint)
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(red: 195 / 255, green: 190 / 255, blue: 220 / 255))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(engine.messages) { message in
                            bubble(message.speaker, message.text, isUser: message.isUser)
                                .id(message.id)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }

                        if engine.isListening {
                            bubble(
                                "You (Listening...)",
                                engine.liveTranscript.isEmpty ? "Speak into the microphone..." : engine.liveTranscript,
                                isUser: true
                            )
                            .opacity(0.88)
                            .id("live-user-transcript")
                            .transition(.opacity)
                        }

                        if engine.isBotThinking {
                            bubble(
                                engine.botSpeakerName,
                                "Replying...",
                                isUser: false
                            )
                            .opacity(0.75)
                            .id("bot-thinking-bubble")
                            .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: .infinity)
                .onChange(of: engine.messages.count) { _, _ in
                    if let lastId = engine.messages.last?.id {
                        withAnimation(.easeOut(duration: 0.3)) {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: engine.liveTranscript) { _, _ in
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("live-user-transcript", anchor: .bottom)
                    }
                }
                .onChange(of: engine.isBotThinking) { _, thinking in
                    if thinking {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo("bot-thinking-bubble", anchor: .bottom)
                        }
                    }
                }
            }

            VStack(spacing: 0) {
                UniversalMicrophoneButton(
                    isListening: engine.isListening,
                    disabled: engine.isBotThinking || engine.isConversationEnded,
                    action: { engine.toggleMicrophone() }
                )

                ZStack {
                    if isAnalyzingSpeech {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(.white)
                            Text("Analyzing your speech...")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                    } else if engine.userTurnCount >= 1 {
                        PrimaryActionButton(title: "Finish") {
                            Task { await finishAndAnalyze() }
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .padding(.top, 16)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            state.hasAttemptedDialScene = true
            engine.startScenario(selectedScenario, isIntroDemo: false)
        }
        .onDisappear {
            engine.stopAllAudio()
        }
        .onChange(of: engine.isConversationEnded) { _, ended in
            if ended && stage == .conversation && !isAnalyzingSpeech {
                Task { await finishAndAnalyze() }
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: engine.isListening)
    }

    private func bubble(_ speaker: String, _ text: String, isUser: Bool) -> some View {
        HStack {
            if isUser { Spacer() }
            VStack(alignment: .leading, spacing: 4) {
                Text(speaker)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                Text(text)
                    .font(.system(size: 13, design: .rounded))
                    .lineSpacing(2)
            }
            .foregroundStyle(isUser ? .black : .white)
            .padding(14)
            .background(isUser ? Color(red: 226 / 255, green: 229 / 255, blue: 250 / 255) : Color(red: 35 / 255, green: 39 / 255, blue: 78 / 255))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            if !isUser { Spacer() }
        }
    }

    /// Stops audio, submits all recorded user-turn WAVs to `StutterDetectorClient`,
    /// deduplicates detected stuttered words, computes the 0–10 smoothness score,
    /// records `.dialScene` progress, and transitions to `analysisView`.
    @MainActor
    private func finishAndAnalyze() async {
        engine.stopAllAudio()
        let urls = engine.recordedTurnURLs
        if !urls.isEmpty {
            isAnalyzingSpeech = true
            var allSessionWords: [String] = []
            var seenWords = Set<String>()
            var totalWordsSpoken = 0
            var totalEvents = 0
            var anySucceeded = false

            // Analyze each recorded user turn and merge stutter events/words across the call.
            for url in urls {
                if let result = try? await StutterDetectorClient().analyzeAudio(fileURL: url) {
                    anySucceeded = true
                    totalEvents += result.summary.stutterEvents
                    totalWordsSpoken += result.transcript.count
                    let newWords = state.recordDetectedStutterWords(from: result)
                    for word in newWords {
                        let key = word.lowercased()
                        if !seenWords.contains(key) {
                            seenWords.insert(key)
                            allSessionWords.append(word)
                        }
                    }
                }
                // Remove temporary turn WAV file after analysis.
                try? FileManager.default.removeItem(at: url)
            }

            detectedWordsInSession = allSessionWords
            if anySucceeded {
                // Compute 0–10 smoothness score from unique stuttered words vs. total spoken words.
                let smooth = AppState.smoothScore(
                    stutteredWordCount: allSessionWords.count,
                    totalWordsSpoken: totalWordsSpoken
                )
                computedScoreText = String(format: "%.1f", smooth)
                if totalWordsSpoken == 0 {
                    speechAnalysisSubtitle = "No speech detected during this session."
                } else if !allSessionWords.isEmpty {
                    speechAnalysisSubtitle = "Stuttered words (\(allSessionWords.count)/\(max(totalWordsSpoken, allSessionWords.count)) words) added to BeatBuddy:"
                } else {
                    speechAnalysisSubtitle = "No stutters detected (\(totalEvents) events). Great fluency!"
                }
            } else {
                computedScoreText = "0.0"
                speechAnalysisSubtitle = "Unable to calculate score. Start the stutter API server to analyze fluency."
            }
            isAnalyzingSpeech = false
        } else {
            computedScoreText = "0.0"
            speechAnalysisSubtitle = "No speech detected during this session."
        }

        let finalScore = Double(computedScoreText ?? "0.0") ?? 0.0
        state.recordExerciseScore(.dialScene, score: finalScore)
        state.completeDialScene()
        withAnimation(.easeInOut(duration: 0.25)) {
            stage = .analysis
        }
    }

    private var analysisView: some View {
        let scoreVal = Double(computedScoreText ?? "0.0") ?? 0.0
        return ExerciseAnalysisSkeletonView(
            scoreText: computedScoreText ?? "0.0",
            maxScoreText: "/ 10",
            subtitle: speechAnalysisSubtitle ?? "Unable to calculate score.",
            affirmation: scoreVal > 0 ? "Great progress today!" : "Try again whenever you're ready!",
            wordsList: detectedWordsInSession,
            selectedWords: $state.beatBuddySelectedWords,
            onDone: {
                state.navigate(to: .homeDashboard)
            }
        )
    }
}

#Preview("Dial Scene") {
    DialSceneView(
        state: AppState()
    )
}





