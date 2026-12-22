import Foundation
import GlossRetrieve
import Testing

@testable import gloss_eval

@Suite struct EvalOptionsTests {
    @Test func defaultsPointAtTheRepositoryLayout() throws {
        let options = try EvalOptions(arguments: [])
        #expect(options.corpus.relativePath == "Evals/open-corpus")
        #expect(options.questions.relativePath == "Evals/questions.json")
        #expect(options.results.relativePath == "Evals/results")
        #expect(options.configuration == HybridRetriever.Configuration())
        #expect(options.writesReport)
        #expect(!options.generatesAnswers)
    }

    @Test func readsEveryOption() throws {
        let options = try EvalOptions(arguments: [
            "--corpus", "Evals/corpus", "--questions", "mine.json", "--results", "out",
            "--method", "keyword", "--top-k", "8", "--threshold", "0.85", "--keyword-weight", "2", "--chunk-size", "150", "--answers", "--no-report",
        ])
        #expect(options.corpus.relativePath == "Evals/corpus")
        #expect(options.questions.relativePath == "mine.json")
        #expect(options.results.relativePath == "out")
        #expect(options.configuration.method == .keyword)
        #expect(options.configuration.topK == 8)
        #expect(options.configuration.similarityThreshold == 0.85)
        #expect(!options.writesReport)
        #expect(options.generatesAnswers)
        #expect(options.configuration.keywordWeight == 2)
        #expect(options.chunker.targetTokens == 150)
        #expect(options.chunker.maxTokens == 250)
    }

    @Test(arguments: [
        (["--top-k", "0"], EvalOptions.ParseError.invalidValue(option: "--top-k", value: "0")),
        (["--method", "bm25"], .invalidValue(option: "--method", value: "bm25")),
        (["--threshold", "2"], .invalidValue(option: "--threshold", value: "2")),
        (["--corpus"], .missingValue("--corpus")),
        (["--verbose"], .unknownOption("--verbose")),
    ])
    func rejectsBadArguments(arguments: [String], error: EvalOptions.ParseError) {
        #expect(throws: error) {
            try EvalOptions(arguments: arguments)
        }
    }
}
