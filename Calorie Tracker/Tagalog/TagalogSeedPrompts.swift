import Foundation

struct TagalogSeedPrompt: Identifiable, Hashable {
    let id: String
    let filipino: String
    let english: String
    let tags: [String]
    let difficulty: CEFRLevel
}

enum TagalogSeedDeck {
    static let prompts: [TagalogSeedPrompt] = [
        TagalogSeedPrompt(
            id: "greet-hello",
            filipino: "Kumusta ka?",
            english: "How are you?",
            tags: ["greetings"],
            difficulty: .a1
        ),
        TagalogSeedPrompt(
            id: "greet-morning",
            filipino: "Magandang umaga.",
            english: "Good morning.",
            tags: ["greetings"],
            difficulty: .a1
        ),
        TagalogSeedPrompt(
            id: "food-hungry",
            filipino: "Gutom na ako.",
            english: "I'm hungry.",
            tags: ["food"],
            difficulty: .a1
        ),
        TagalogSeedPrompt(
            id: "food-order",
            filipino: "Pakiabot po ng tubig.",
            english: "Could you pass the water, please?",
            tags: ["food", "polite"],
            difficulty: .a2
        ),
        TagalogSeedPrompt(
            id: "family-ask",
            filipino: "Kamusta ang pamilya mo?",
            english: "How is your family?",
            tags: ["family"],
            difficulty: .a2
        ),
        TagalogSeedPrompt(
            id: "errand-store",
            filipino: "Pupunta ako sa tindahan.",
            english: "I'm going to the store.",
            tags: ["errands"],
            difficulty: .a2
        ),
        TagalogSeedPrompt(
            id: "thanks",
            filipino: "Salamat, ang bait mo.",
            english: "Thank you, you're kind.",
            tags: ["greetings"],
            difficulty: .a1
        ),
        TagalogSeedPrompt(
            id: "directions",
            filipino: "Nasaan ang banyo?",
            english: "Where is the bathroom?",
            tags: ["errands"],
            difficulty: .a1
        ),
        TagalogSeedPrompt(
            id: "weather",
            filipino: "Mainit ngayon, ano?",
            english: "It's hot today, right?",
            tags: ["daily"],
            difficulty: .a2
        ),
        TagalogSeedPrompt(
            id: "free-talk-day",
            filipino: "Ano ang ginawa mo ngayon?",
            english: "What did you do today?",
            tags: ["freeTalk"],
            difficulty: .b1
        ),
        TagalogSeedPrompt(
            id: "comprehension-food",
            filipino: "Masarap ba ang pagkain?",
            english: "Is the food delicious?",
            tags: ["food", "comprehension"],
            difficulty: .a2
        ),
        TagalogSeedPrompt(
            id: "polite-sorry",
            filipino: "Pasensya na, hindi ko sinadya.",
            english: "Sorry, I didn't mean to.",
            tags: ["polite"],
            difficulty: .b1
        )
    ]

    static func nextPrompt(after lastID: String? = nil, favoring level: CEFRLevel = .a1) -> TagalogSeedPrompt {
        let ranked = prompts.sorted { lhs, rhs in
            abs(lhs.difficulty.rankDistance(to: level)) < abs(rhs.difficulty.rankDistance(to: level))
        }
        if let lastID, let index = ranked.firstIndex(where: { $0.id == lastID }) {
            return ranked[(index + 1) % ranked.count]
        }
        return ranked.first ?? prompts[0]
    }
}

private extension CEFRLevel {
    func rankDistance(to other: CEFRLevel) -> Int {
        let order: [CEFRLevel] = [.a1, .a2, .b1, .b2, .c1, .c2]
        let a = order.firstIndex(of: self) ?? 0
        let b = order.firstIndex(of: other) ?? 0
        return a - b
    }
}
