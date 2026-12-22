import NaturalLanguage

/// Picks the words of a question worth looking up in the keyword index.
///
/// Words like "what", "the" and "is" appear in nearly every passage. Left in,
/// they would make every question look like it has a keyword match. A fixed
/// list keeps this the same on every device, unlike a part-of-speech tagger,
/// whose models aren't always installed.
enum KeywordQuery {
    private static let commonWords: Set<String> = [
        // Articles, conjunctions and prepositions
        "a", "an", "the", "and", "or", "but", "nor", "so", "yet", "if", "then", "than",
        "of", "in", "on", "at", "by", "for", "with", "without", "about", "above", "below",
        "into", "onto", "from", "to", "up", "down", "out", "over", "under", "between",
        "through", "during", "before", "after", "since", "until", "per", "via", "as",
        // Auxiliary and modal verbs
        "is", "am", "are", "was", "were", "be", "been", "being",
        "do", "does", "did", "doing", "done", "have", "has", "had", "having",
        "can", "could", "will", "would", "shall", "should", "may", "might", "must",
        // What's left of negative contractions such as "doesn't"
        "don", "doesn", "didn", "isn", "aren", "wasn", "weren", "won", "wouldn",
        "shouldn", "couldn", "haven", "hasn", "hadn",
        // Question words and pronouns
        "what", "which", "who", "whom", "whose", "when", "where", "why", "how",
        "this", "that", "these", "those", "it", "its", "i", "me", "my", "we", "us", "our",
        "you", "your", "he", "him", "his", "she", "her", "they", "them", "their",
        "there", "here",
        // Quantifiers and fillers
        "not", "no", "any", "some", "all", "each", "every", "also", "just", "only",
        "very", "too", "more", "most", "such", "much", "many", "other", "same",
    ]

    /// The remaining words, separated by spaces, each once.
    static func keywords(in question: String) -> String {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = question
        var seen: Set<String> = []
        var keywords: [String] = []
        for range in tokenizer.tokens(for: question.startIndex..<question.endIndex) {
            // "what's" becomes "what", and "doesn't" becomes "doesn".
            let word = question[range].prefix { $0 != "'" && $0 != "’" }
            let folded = word.lowercased()
            guard !word.isEmpty, !commonWords.contains(folded), seen.insert(folded).inserted else { continue }
            keywords.append(String(word))
        }
        return keywords.joined(separator: " ")
    }
}
