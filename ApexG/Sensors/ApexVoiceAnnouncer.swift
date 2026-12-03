import AVFoundation
import Foundation

private final class ApexTaggedUtterance: AVSpeechUtterance {
    let token: UInt64

    init(string: String, token: UInt64) {
        self.token = token
        super.init(string: string)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// 车内低打扰语音播报器：利用 duckOthers 柔和闪避背景声音，通过单调递增 Token 与区分中断类型安全归还音频焦点
@MainActor
public final class ApexVoiceAnnouncer: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var isDucking = false
    private var nextToken: UInt64 = 0
    private var activeToken: UInt64?
    private nonisolated(unsafe) var interruptionObserver: NSObjectProtocol?

    public override init() {
        super.init()
        synthesizer.delegate = self
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            let rawType = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleInterruption(rawType: rawType)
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

        nextToken &+= 1
        let token = nextToken
        activeToken = token

        let utterance = ApexTaggedUtterance(string: text, token: token)
        utterance.voice = AVSpeechSynthesisVoice(language: language == .zhHans ? "zh-CN" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04
        utterance.volume = 0.92

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        activateDuckingSession()
        synthesizer.speak(utterance)
    }

    public func stopSpeaking() {
        activeToken = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        deactivateDuckingSession()
    }

    private func handleInterruption(rawType: UInt?) {
        guard let rawType, let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        switch type {
        case .began:
            // 系统强制抢占期间只停止合成器，保留 isDucking 状态待 .ended 安全归还或覆盖
            activeToken = nil
            if synthesizer.isSpeaking {
                synthesizer.stopSpeaking(at: .immediate)
            }
        case .ended:
            deactivateDuckingSession()
        @unknown default:
            break
        }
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
        let token = (utterance as? ApexTaggedUtterance)?.token
        Task { @MainActor [weak self] in
            guard let self, let token, self.activeToken == token else { return }
            self.activeToken = nil
            self.deactivateDuckingSession()
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let token = (utterance as? ApexTaggedUtterance)?.token
        Task { @MainActor [weak self] in
            guard let self, let token, self.activeToken == token else { return }
            self.activeToken = nil
            self.deactivateDuckingSession()
        }
    }
}
