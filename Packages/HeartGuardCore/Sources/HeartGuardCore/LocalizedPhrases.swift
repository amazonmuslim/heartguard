import Foundation

/// Frases que la app lee en voz alta.
///
/// El texto sale del bundle de la app, que en watchOS sigue por defecto el idioma
/// del sistema, asi que la frase "Me esta dando un infarto" se oye en el idioma
/// configurado en el reloj. La tabla de abajo es la red de seguridad para los
/// idiomas que no tengan traduccion cargada en el bundle.
public enum LocalizedPhrases {

    /// Claves de los avisos que se pronuncian.
    public enum Key: String, CaseIterable {
        case alertHeartAttackSpoken
        case alertNoPulseSpoken
        case alertCallingSpoken
        case alertCancelledSpoken
        case checkWatchSpoken
    }

    /// Traducciones de respaldo por idioma (codigo ISO 639-1).
    public static let fallbacks: [String: String] = [
        "es": "Me esta dando un infarto",
        "en": "I am having a heart attack",
        "pt": "Estou tendo um infarto",
        "fr": "Je fais une crise cardiaque",
        "de": "Ich habe einen Herzinfarkt",
        "it": "Sto avendo un infarto",
        "ca": "Estic tenint un infart",
        "nl": "Ik krijg een hartinfarct",
        "ru": "У меня инфаркт",
        "uk": "У мене інфаркт",
        "pl": "Mam zawał serca",
        "tr": "Kalp krizi geçiriyorum",
        "sv": "Jag har hjärtinfarkt",
        "no": "Jeg har hjerteinfarkt",
        "da": "Jeg har et hjerteinfarkt",
        "fi": "Minulla on sydäninfarkti",
        "el": "Έχω έμφραγμα",
        "ja": "心臓発作です",
        "ko": "심장마비입니다",
        "zh": "我心脏病发作了",
        "ar": "لدي نوبة قلبية",
        "hi": "मुझे दिल का दौरा पड़ रहा है",
        "he": "התקף לב",
        "id": "Saya mengalami serangan jantung",
        "ms": "Saya mengalami serangan jantung",
        "vi": "Tôi đang bị đau tim",
        "th": "ฉันกำลังมีอาการหัวใจวิกฤต"
    ]

    /// Idioma que el usuario tiene configurado en el reloj.
    public static var systemLanguage: String {
        Locale.preferredLanguages.first ?? "es"
    }

    /// Codigo ISO 639-1 del idioma del sistema (sin pais).
    public static var systemLanguageCode: String {
        let language = Locale.preferredLanguages.first ?? "es"
        return Locale(identifier: language).language.languageCode?.identifier
            ?? String(language.prefix(2))
    }

    /// Texto de la frase en el idioma del sistema, con respaldo en espanol.
    public static func text(for key: Key) -> String {
        let localized = NSLocalizedString(key.rawValue, comment: "Aviso de HeartGuard")
        if !localized.isEmpty && localized != key.rawValue {
            return localized
        }
        return fallbacks[key.rawValue] ?? fallbacks[systemLanguageCode] ?? "Me esta dando un infarto"
    }
}
