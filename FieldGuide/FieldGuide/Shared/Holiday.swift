import Foundation

/// The winter holidays: their stickers and tape, a drawing idea for each day of December,
/// and the words a card starts with. Everything goes by the phone's own calendar.
enum Holiday {
    /// Emoji offered as holiday stickers.
    static let stickers = [
        "🎄", "🌲", "🎁", "🎀", "⛄️", "☃️", "❄️", "🌟", "🔔", "🕯️", "🕎", "🪔",
        "🦌", "🧣", "🧤", "🧦", "🍪", "🥛", "☕️", "🫖", "🍊", "🍬", "🥂", "🎉",
    ]

    /// From the middle of November until Twelfth Night, holiday things come first.
    static func isSeason(_ date: Date = .now, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: date)
        switch parts.month {
        case 11: return (parts.day ?? 0) >= 15
        case 12: return true
        case 1: return (parts.day ?? 99) <= 6
        default: return false
        }
    }

    /// Today's drawing idea, in December only.
    static func prompt(on date: Date = .now, calendar: Calendar = .current) -> String? {
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard parts.month == 12, let day = parts.day, prompts.indices.contains(day - 1) else { return nil }
        return prompts[day - 1]
    }

    /// One for each day of December, in order.
    static let prompts = [
        "The first cold morning. What does the light look like?",
        "A mug of something warm, from above.",
        "A bare tree against the sky.",
        "Your window, and whatever is on the other side of it.",
        "A pair of gloves, one on, one off.",
        "Something you'd like to give away.",
        "A pine cone, as large as the page.",
        "The coat by the door.",
        "Steam, or breath, or fog. Try to draw air.",
        "A shop window after dark.",
        "Three small things on your table, as they are.",
        "A bird at the feeder, or one you remember.",
        "Paper, ribbon and a pair of scissors.",
        "The view from where you sit right now.",
        "A candle and the shadow it throws.",
        "Something sweet, half eaten.",
        "A road or path you walk most days.",
        "A sprig of something green.",
        "Someone's hands while they're busy.",
        "A string of lights, unplugged and tangled.",
        "The longest night. Draw only what the lamp shows.",
        "A card or letter you were sent.",
        "The kitchen at its busiest.",
        "Something wrapped. Guess what's inside.",
        "The table after everyone has gone.",
        "A walk the day after. What's quiet now?",
        "Your shoes by the door, with their mud.",
        "Something new you were given.",
        "A page of small things from this year.",
        "A map of a place you went this year, from memory.",
        "The last light of the year.",
    ]

    /// What a card says until you change it.
    static func cardMessage(on date: Date = .now, calendar: Calendar = .current) -> String {
        isSeason(date, calendar: calendar) ? "Happy holidays, and every good thing in the new year." : ""
    }
}
