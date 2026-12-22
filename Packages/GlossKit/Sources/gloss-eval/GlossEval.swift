import Foundation
import GlossCore
import GlossEmbed
import GlossIndex
import GlossRetrieve

@main
struct GlossEval {
    /// Results kept per question, so MRR can see past the top k.
    static let depth = 20

    enum EvalError: Error, CustomStringConvertible {
        case invalidQuestions([String])

        var description: String {
            switch self {
            case .invalidQuestions(let problems):
                "The question set has problems:\n" + problems.map { "  \($0)" }.joined(separator: "\n")
            }
        }
    }

    static func main() async {
        do {
            let options = try EvalOptions(arguments: Array(CommandLine.arguments.dropFirst()))
            if options.showsHelp {
                print(EvalOptions.usage)
            } else {
                try await run(options)
            }
        } catch {
            FileHandle.standardError.write(Data("gloss-eval: \(error)\n".utf8))
            exit(1)
        }
    }

    static func run(_ options: EvalOptions) async throws {
        let questions = try JSONDecoder().decode([EvalQuestion].self, from: Data(contentsOf: options.questions))
        try check(questions, corpus: nil)

        let directory = FileManager.default.temporaryDirectory.appending(path: "gloss-eval-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try GlossStore(directory: directory)
        let embedder = NLContextualEmbedder()

        print("Indexing \(options.corpus.path(percentEncoded: false))…")
        let (summary, collections) = try await Corpus.index(options.corpus, into: store, embedder: embedder)
        let fileNames = Set(try await store.documents().map(\.fileName))
        try check(questions, corpus: (fileNames, Set(collections.keys)))
        print("Indexed \(summary.documents) documents and \(summary.pages) pages in \(String(format: "%.1f", summary.indexingSeconds)) s.")

        var configuration = options.configuration
        configuration.topK = max(options.configuration.topK, depth)
        let retriever = HybridRetriever(
            store: store,
            vectors: VectorCache(store: store),
            embedder: embedder,
            configuration: configuration
        )

        var outcomes: [QuestionOutcome] = []
        for question in questions {
            let scope = question.collection.flatMap { collections[$0] }.map(SearchScope.collection) ?? .allDocuments
            let start = ContinuousClock.now
            let result = try await retriever.retrieve(question.question, in: scope)
            let elapsed = ContinuousClock.now - start
            outcomes.append(QuestionOutcome(
                id: question.id,
                question: question.question,
                answerable: question.answerable,
                expected: question.expected,
                retrieved: result.passages.map {
                    EvalQuestion.Source(file: $0.passage.document.fileName, page: $0.passage.chunk.pageNumber)
                },
                bestSimilarity: result.bestSimilarity,
                keywordMatchCount: result.keywordMatchCount,
                isRelevant: result.isRelevant,
                milliseconds: Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000
            ))
        }

        let report = EvalReport(
            date: .now,
            commit: Git.shortCommit(),
            hasUncommittedChanges: Git.hasUncommittedChanges(),
            settings: EvalReport.Settings(options.configuration),
            corpus: summary,
            metrics: RetrievalMetrics(outcomes: outcomes, topK: options.configuration.topK),
            thresholds: ThresholdResult.sweep(outcomes, countingKeywords: true),
            similarityOnlyThresholds: ThresholdResult.sweep(outcomes, countingKeywords: false),
            questions: outcomes
        )
        let previous = EvalReport.latest(in: options.results, excluding: report.name)
        print("")
        print(report.markdown(comparedWith: previous))
        if options.writesReport {
            try report.write(to: options.results, comparedWith: previous)
            print("Wrote \(options.results.appending(path: report.name).path(percentEncoded: false)).json and .md")
        }
    }

    /// Checks the questions on their own, and against the corpus if it's given.
    static func check(
        _ questions: [EvalQuestion],
        corpus: (fileNames: Set<String>, collections: Set<String>)?
    ) throws {
        var problems: [String] = []
        var seen: Set<String> = []
        for question in questions {
            if !seen.insert(question.id).inserted {
                problems.append("\(question.id) is used more than once.")
            }
            if question.answerable == question.expected.isEmpty {
                problems.append("\(question.id) needs expected pages if and only if it's answerable.")
            }
            if question.expected.contains(where: { $0.page < 1 }) {
                problems.append("\(question.id) has a page number below 1.")
            }
            guard let corpus else { continue }
            if let collection = question.collection, !corpus.collections.contains(collection) {
                problems.append("\(question.id) asks about \(collection), which isn't a collection in the corpus.")
            }
            for source in question.expected where !corpus.fileNames.contains(source.file) {
                problems.append("\(question.id) expects \(source.file), which isn't in the corpus.")
            }
        }
        guard problems.isEmpty else { throw EvalError.invalidQuestions(problems) }
    }
}
