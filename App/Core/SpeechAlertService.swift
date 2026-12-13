import AVFoundation
import Foundation
import HeartGuardCore

/// Lee los avisos en voz alta usando la voz del idioma configurado en el reloj.
///
/// El texto sale del bundle de la app (que en watchOS hereda el idioma del sistema)
/// y la voz se elige con AVSpeechSynthesisVoice(language:) usando
/// Locale.preferredLanguages, es decir, el idioma por defecto del Apple Watch.
final class SpeechAlertService {

    private let synthesizer = AVSpeechSynthesizer()
    private var audioSessionReady = false

    /// Idioma que se esta usando (codigo ISO 639-1).
    private(set) var currentLanguage: String = LocalizedPhrases.systemLanguageCode

    /// Pronuncia una frase del catalogo de avisos.
    func speak(_ key: LocalizedPhrases.Key) {
        speakText(LocalizedPhrases.text(for: key))
    }

    /// Pronuncia un texto arbitrario.
    func speakText(_ text: String) {
        guard !text.isEmpty else { return }
        prepareAudioSession()

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = bestVoice()
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0.1
        currentLanguage = utterance.voice?.language ?? currentLanguage

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .word)
        }
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// Estado actual del motor de voz (util para depurar en el dispositivo).
    var isSpeaking: Bool { synthesizer.isSpeaking }

    // MARK: - Privado

    private func bestVoice() -> AVSpeechSynthesisVoice {
        let preferred = Locale.preferredLanguages.first ?? "es"
        if let voice = AVSpeechSynthesisVoice(language: preferred) { return voice }
        if let code = Locale(identifier: preferred).language.languageCode?.identifier,
           let voice = AVSpeechSynthesisVoice(language: code) { return voice }
        if let voice = AVSpeechSynthesisVoice(language: LocalizedPhrases.systemLanguageCode) { return voice }
        return AVSpeechSynthesisVoice()
    }

    private func prepareAudioSession() {
        guard !audioSessionReady else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio,
                                    options: [.interruptSpokenAudioAndMixWithOthers])
        } catch {
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        }
        try? session.setActive(true, options: [])
        audioSessionReady = true
    }
}
