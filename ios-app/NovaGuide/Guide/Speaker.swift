import AVFoundation
import UIKit

/// Reads steps aloud with the iOS system voice (project rules, Approved Exceptions, 2026-10-27). While VoiceOver runs,
/// VoiceOver says them instead, in the user's own VoiceOver voice and speed, so two voices never talk at once.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var lastUtterance: AVSpeechUtterance?
    private var onFinish: (() -> Void)?
    /// The last line handed to VoiceOver, until VoiceOver has said it.
    private var announced: String?
    private var announceTimeout: Task<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
        // Playback, so the steps are heard even with the ring/silent switch on.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        NotificationCenter.default.addObserver(self, selector: #selector(announcementFinished(_:)),
                                               name: UIAccessibility.announcementDidFinishNotification, object: nil)
    }

    /// Reads `text` in `voice`; words marked as printed on the device («warm») are read in `labelVoice`, so a Turkish
    /// voice doesn't mispronounce an English label. Each switch is a separate utterance, with a very short pause.
    /// `onFinish` runs when the last word has been said, not if something else interrupts it.
    func speak(_ text: String, voice: String, labelVoice: String? = nil, onFinish: (() -> Void)? = nil) {
        self.onFinish = onFinish
        lastUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        endAnnouncement()
        guard !text.isEmpty else { return }
        let labelVoice = labelVoice ?? voice
        if UIAccessibility.isVoiceOverRunning {
            announce(text, voice: voice, labelVoice: labelVoice)
            return
        }
        try? AVAudioSession.sharedInstance().setActive(true)
        let parts = labelVoice == voice
            ? [(GuideText.display(text), voice)]
            : GuideText.segments(text).map { ($0.text, $0.isLabel ? labelVoice : voice) }
        for (part, language) in parts where !part.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let utterance = AVSpeechUtterance(string: part)
            utterance.voice = Self.bestVoice(for: language) ?? AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92  // a little slower for older listeners
            synthesizer.speak(utterance)
            lastUtterance = utterance
        }
    }

    /// The best voice this iPhone has for a language: Premium, then Enhanced, then the default. Users download the
    /// better ones in iOS Settings; they are still the system's voices (project rules, Approved Exceptions).
    static func bestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix(language.prefix(2)) && $0.quality != .default
                && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        let best = candidates.max { rank($0, language) < rank($1, language) }
        return best ?? AVSpeechSynthesisVoice(language: language)
            ?? AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix(language.prefix(2)) }
    }

    private static func rank(_ voice: AVSpeechSynthesisVoice, _ language: String) -> Int {
        voice.quality.rawValue * 2 + (voice.language == language ? 1 : 0)
    }

    /// "Yelda · Enhanced", for Settings.
    static func voiceDescription(for language: String) -> String {
        guard let voice = bestVoice(for: language) else { return "" }
        let quality = switch voice.quality {
        case .premium: String(localized: "Premium", bundle: .ui)
        case .enhanced: String(localized: "Enhanced", bundle: .ui)
        default: String(localized: "Standard", bundle: .ui)
        }
        return "\(voice.name) · \(quality)"
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard utterance === lastUtterance else { return }
        let finished = onFinish
        onFinish = nil
        DispatchQueue.main.async { finished?() }
    }

    var isSpeaking: Bool { synthesizer.isSpeaking || announced != nil }

    /// VoiceOver can't be silenced from here; the user stops it with a two-finger tap. Its end no longer counts.
    func stop() {
        onFinish = nil
        synthesizer.stopSpeaking(at: .immediate)
        endAnnouncement()
    }

    // MARK: VoiceOver

    /// Queued after what VoiceOver is saying now, so it doesn't cut off the button the user just touched.
    private func announce(_ text: String, voice: String, labelVoice: String) {
        let line = Self.announcement(text, voice: voice, labelVoice: labelVoice,
                                     voiceOverLanguage: Locale.preferredLanguages.first ?? "en")
        announced = line.string
        UIAccessibility.post(notification: .announcement, argument: line)
        // In case VoiceOver never reports the end (it was turned off, or the line was dropped).
        let seconds = Self.announcementSeconds(line.string)
        announceTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.announced == line.string else { return }
            self.finishAnnouncement()
        }
    }

    /// The line for VoiceOver. VoiceOver speaks the iPhone's language; a part in another language is marked with it, so
    /// a printed English label, or a step in the language the user speaks, gets the right voice.
    static func announcement(_ text: String, voice: String, labelVoice: String, voiceOverLanguage: String) -> NSAttributedString {
        let line = NSMutableAttributedString()
        for segment in GuideText.segments(text) {
            let language = segment.isLabel ? labelVoice : voice
            var attributes: [NSAttributedString.Key: Any] = [:]
            if !language.hasPrefix(String(voiceOverLanguage.prefix(2))) {
                attributes[.accessibilitySpeechLanguage] = language
            }
            line.append(NSAttributedString(string: segment.text, attributes: attributes))
        }
        line.addAttribute(.accessibilitySpeechQueueAnnouncement, value: true, range: NSRange(location: 0, length: line.length))
        return line
    }

    /// A generous guess at how long VoiceOver takes to say a line, at a slow speaking rate.
    static func announcementSeconds(_ text: String) -> Double { 3 + Double(text.count) * 0.09 }

    @objc private func announcementFinished(_ note: Notification) {
        let said = note.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
        DispatchQueue.main.async { [weak self] in
            guard let self, let announced = self.announced, said == announced else { return }
            self.finishAnnouncement()
        }
    }

    private func finishAnnouncement() {
        endAnnouncement()
        let finished = onFinish
        onFinish = nil
        finished?()
    }

    private func endAnnouncement() {
        announced = nil
        announceTimeout?.cancel()
        announceTimeout = nil
    }
}
