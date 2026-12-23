import FolioCore

/// The sections of the develop panel: whether one was changed, and how it goes back to
/// the start.
enum DevelopSection: String, CaseIterable {
    case whiteBalance, tone, presence, monochrome, curve, hsl, detail, masks

    var title: String {
        switch self {
        case .whiteBalance: L10n.text("Weißabgleich", en: "White Balance")
        case .tone: L10n.text("Tonwerte", en: "Tone")
        case .presence: L10n.text("Präsenz", en: "Presence")
        case .monochrome: L10n.text("Schwarzweiß", en: "Black & White")
        case .curve: L10n.text("Gradationskurve", en: "Tone Curve")
        case .hsl: L10n.text("Farbe (HSL)", en: "Color (HSL)")
        case .detail: L10n.text("Details", en: "Detail")
        case .masks: L10n.text("Lokale Anpassungen", en: "Local Adjustments")
        }
    }

    func isEdited(_ settings: DevelopSettings) -> Bool {
        var plain = settings
        reset(&plain)
        return plain != settings
    }

    /// Tone and Presence share one part of the settings, so each resets its own fields.
    func reset(_ settings: inout DevelopSettings) {
        let start = DevelopSettings()
        switch self {
        case .whiteBalance: settings.whiteBalance = nil
        case .tone:
            var tone = start.tone
            tone.vibrance = settings.tone.vibrance
            tone.saturation = settings.tone.saturation
            settings.tone = tone
        case .presence:
            settings.tone.vibrance = start.tone.vibrance
            settings.tone.saturation = start.tone.saturation
        case .monochrome: settings.monochrome = start.monochrome
        case .curve: settings.curve = start.curve
        case .hsl: settings.hsl = start.hsl
        case .detail: settings.detail = start.detail
        case .masks: settings.masks = start.masks
        }
    }
}
