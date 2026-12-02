import AVFoundation
import Foundation

/// 车内低打扰语音播报器：利用 duckOthers 柔和闪避背景声音，并在中断或退后台时及时归还音频通道
@MainActor
public final class ApexVoiceAnnouncer: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var isDucking = false
    private var activeUtterance: AVSpeechUtterance?
    private var currentUtteranceID: ObjectIdentifier?
    private nonisolated(unsafe) var interruptionObserver: NSObjectProtocol?

    public override init() {
        super.init()
        synthesizer.delegate = self
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stopSpeaking()
            }
        }
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public func speak(_ text: String, language: ApexResolvedLanguage) {
        guard !text.isEmpty else { return }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language == .zhHans ? "zh-CN" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04
        utterance.volume = 0.92

        // 保持对当前活跃 utterance 的强引用并记录 Sendable ID，杜绝旧回调错关新音频会话或并发数据竞争
        activeUtterance = utterance
        currentUtteranceID = ObjectIdentifier(utterance)
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        activateDuckingSession()
        synthesizer.speak(utterance)
    }

    public func stopSpeaking() {
        activeUtterance = nil
        currentUtteranceID = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        deactivateDuckingSession()
    }

    private func activateDuckingSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers, .duckOthers])
        try? session.setActive(true, options: [])
        isDucking = true
    }

    private func deactivateDuckingSession() {
        guard isDucking else { return }
        isDucking = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finishedID = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, self.currentUtteranceID == finishedID else { return }
            self.activeUtterance = nil
            self.currentUtteranceID = nil
            self.deactivateDuckingSession()
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let cancelledID = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, self.currentUtteranceID == cancelledID else { return }
            self.activeUtterance = nil
            self.currentUtteranceID = nil
            self.deactivateDuckingSession()
        }
    }
}
