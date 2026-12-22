import Foundation
import GlossIngest
import GlossRetrieve

struct EvalOptions {
    enum ParseError: Error, Equatable, CustomStringConvertible {
        case unknownOption(String)
        case missingValue(String)
        case invalidValue(option: String, value: String)

        var description: String {
            switch self {
            case .unknownOption(let option): "Unknown option \(option)."
            case .missingValue(let option): "\(option) needs a value."
            case .invalidValue(let option, let value): "\(value) isn't a valid value for \(option)."
            }
        }
    }

    static let usage = """
        Usage: gloss-eval [options]

          --corpus <dir>       Documents to index. Each folder is a collection.
                               Default: Evals/open-corpus
          --questions <file>   Default: Evals/questions.json
          --results <dir>      Where reports are written. Default: Evals/results
          --method <name>      keyword-first, hybrid, vector or keyword.
                               Default: keyword-first
          --top-k <n>          Passages kept per question. Default: 5
          --keyword-weight <x> How much keyword ranks count next to vector ranks.
                               Default: the app's
          --chunk-size <n>     Tokens a chunk grows to. Default: the app's
          --threshold <x>      Similarity that counts as found. Default: the app's
          --answers            Also generate answers with the on-device model and
                               score them. Takes several minutes
          --no-report          Print the summary without writing a report
        """

    var corpus = URL(filePath: "Evals/open-corpus")
    var questions = URL(filePath: "Evals/questions.json")
    var results = URL(filePath: "Evals/results")
    var configuration = HybridRetriever.Configuration()
    var chunker = Chunker()
    var generatesAnswers = false
    var writesReport = true
    var showsHelp = false

    init(arguments: [String]) throws(ParseError) {
        var remaining = arguments[...]
        func value(for option: String) throws(ParseError) -> String {
            guard let value = remaining.popFirst() else { throw .missingValue(option) }
            return value
        }
        while let option = remaining.popFirst() {
            switch option {
            case "--corpus":
                corpus = URL(filePath: try value(for: option))
            case "--questions":
                questions = URL(filePath: try value(for: option))
            case "--results":
                results = URL(filePath: try value(for: option))
            case "--method":
                let text = try value(for: option)
                guard let method = HybridRetriever.Configuration.Method(rawValue: text) else {
                    throw .invalidValue(option: option, value: text)
                }
                configuration.method = method
            case "--top-k":
                let text = try value(for: option)
                guard let topK = Int(text), topK > 0 else { throw .invalidValue(option: option, value: text) }
                configuration.topK = topK
            case "--keyword-weight":
                let text = try value(for: option)
                guard let weight = Double(text), weight > 0, weight.isFinite else {
                    throw .invalidValue(option: option, value: text)
                }
                configuration.keywordWeight = weight
            case "--chunk-size":
                let text = try value(for: option)
                guard let size = Int(text), size > 0 else { throw .invalidValue(option: option, value: text) }
                chunker = Chunker(targetTokens: size, maxTokens: size + 100)
            case "--threshold":
                let text = try value(for: option)
                guard let threshold = Float(text), (-1...1).contains(threshold) else {
                    throw .invalidValue(option: option, value: text)
                }
                configuration.similarityThreshold = threshold
            case "--answers":
                generatesAnswers = true
            case "--no-report":
                writesReport = false
            case "--help", "-h":
                showsHelp = true
            default:
                throw .unknownOption(option)
            }
        }
    }
}
