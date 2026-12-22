import GlossCore
import GlossRetrieve
import Testing

@testable import GlossAnswer

@Suite struct AnswerEngineTests {
    let passages = [passage("Coupling is dependence.", page: 14), passage("Cohesion is focus.", page: 2)]

    func events(
        _ generator: FakeGenerator,
        _ retriever: FakeRetriever,
        question: String = "What is coupling?",
        after previous: Exchange? = nil,
        budget: Int? = nil
    ) async throws -> [AnswerEvent] {
        var configuration = AnswerEngine.Configuration()
        configuration.tokenBudget = budget
        let engine = AnswerEngine(retriever: retriever, generator: generator, configuration: configuration)
        var events: [AnswerEvent] = []
        for try await event in engine.answer(question, in: .allDocuments, after: previous) { events.append(event) }
        return events
    }

    func outcome(_ answer: GlossAnswer) async throws -> AnswerOutcome? {
        let events = try await events(FakeGenerator([answer]), FakeRetriever(passages))
        guard case .finished(let outcome) = events.last else { return nil }
        return outcome
    }

    @Test func reportsPassagesThenTheAnswerAsItGrows() async throws {
        let retriever = FakeRetriever(passages)
        let events = try await events(
            FakeGenerator([
                GlossAnswer(answer: "Dependence [S", citations: [], notFound: false),
                GlossAnswer(answer: "Dependence [S1].", citations: ["S1"], notFound: false),
            ]),
            retriever
        )

        try #require(events.count == 4)
        #expect(events[0] == .retrieved(question: "What is coupling?", retriever.result))
        #expect(events[1] == .partial(CitedAnswer(segments: [.text("Dependence")], sources: [])))
        let answer = CitedAnswer(
            segments: [.text("Dependence "), .citation(number: 1), .text(".")],
            sources: [passages[0]]
        )
        #expect(events[2] == .partial(answer))
        #expect(events[3] == .finished(.answered(answer)))
    }

    @Test func anAnswerWithoutAValidCitationIsUnsupported() async throws {
        let outcome = try await outcome(GlossAnswer(answer: "It's 42 [S8].", citations: ["S8"], notFound: false))
        #expect(outcome == .unsupported(CitedAnswer(segments: [.text("It's 42.")], sources: [])))
    }

    @Test(arguments: [
        GlossAnswer(answer: "", citations: [], notFound: true),
        GlossAnswer(answer: "The sources don't say [S1].", citations: ["S1"], notFound: true),
        GlossAnswer(answer: " ", citations: ["S1"], notFound: false),
    ])
    func notFoundWhenTheModelSaysSoOrWritesNothing(answer: GlossAnswer) async throws {
        #expect(try await outcome(answer) == .notFound)
    }

    @Test func doesNotAskTheModelWhenNothingClearsTheGate() async throws {
        for retriever in [FakeRetriever(passages, isRelevant: false), FakeRetriever([])] {
            let generator = FakeGenerator()
            let events = try await events(generator, retriever)
            #expect(events.last == .finished(.notFound))
            #expect(generator.prompts.isEmpty)
        }
    }

    @Test func reportsPassagesEvenIfTheModelFails() async throws {
        let engine = AnswerEngine(
            retriever: FakeRetriever(passages),
            generator: FakeGenerator(error: .refused)
        )
        var events: [AnswerEvent] = []
        await #expect(throws: GeneratorError.refused) {
            for try await event in engine.answer("Why?", in: .allDocuments) { events.append(event) }
        }
        #expect(events.count == 1)
    }

    @Test func keepsToTheTokenBudget() async throws {
        let generator = FakeGenerator([GlossAnswer(answer: "Yes [S1].", citations: [], notFound: false)])
        _ = try await events(generator, FakeRetriever(passages))
        let full = PromptBuilder.instructions.count + (generator.prompts.first?.count ?? 0)

        let limited = FakeGenerator([GlossAnswer(answer: "Yes [S2].", citations: [], notFound: false)])
        let events = try await events(limited, FakeRetriever(passages), budget: full - 1)
        #expect(limited.prompts.first?.contains("[S2]") == false)
        // S2 was dropped from the prompt, so it can't be cited.
        guard case .finished(.unsupported) = events.last else {
            Issue.record("Expected an unsupported answer")
            return
        }
    }

    @Test func aQuestionAboutSomethingElseNeverReachesTheModel() async throws {
        let generator = FakeGenerator([GlossAnswer(answer: "Port 22 [S1].", citations: [], notFound: false)])
        let engine = AnswerEngine(retriever: FakeRetriever(passages), generator: generator)
        var outcome: AnswerOutcome?
        for try await event in engine.answer("What port does SSH use?", in: .allDocuments) {
            if case .finished(let finished) = event { outcome = finished }
        }
        #expect(outcome == .notFound)
        #expect(generator.prompts.isEmpty)
    }

    @Test func anAnswerWithANumberFromElsewhereLosesItsCitations() async throws {
        let generator = FakeGenerator([GlossAnswer(answer: "It takes 78 days [S1].", citations: [], notFound: false)])
        let events = try await events(generator, FakeRetriever(passages))
        let expected = CitedAnswer(segments: [.text("It takes 78 days.")], sources: [])
        #expect(events.last == .finished(.unsupported(expected)))
    }

    @Suite struct FollowUps {
        let previous = Exchange(question: "What is coupling?", answer: "How much modules depend on each other.")
        let answer = GlossAnswer(answer: "Changes spread [S1].", citations: ["S1"], notFound: false)
        let passages = [passage("Coupling spreads changes.")]

        func ask(_ rewrite: Result<String, GeneratorError>) async throws -> (searched: [String], prompts: [String]) {
            let retriever = FakeRetriever(passages)
            let generator = FakeGenerator([answer], rewrite: rewrite)
            let engine = AnswerEngine(retriever: retriever, generator: generator)
            for try await _ in engine.answer("Why is it bad?", in: .allDocuments, after: previous) {}
            return (retriever.questions, generator.prompts)
        }

        @Test func searchesWithTheRewrittenQuestion() async throws {
            let (searched, prompts) = try await ask(.success("\"Why is coupling bad?\"\nExtra"))
            #expect(searched == ["Why is coupling bad?"])
            #expect(prompts.count == 2)
            #expect(prompts[0].contains(previous.question))
            #expect(prompts[0].contains(previous.answer))
        }

        @Test func neverOffersAnEarlierAnswerAsASource() async throws {
            let (_, prompts) = try await ask(.success("Why is coupling bad?"))
            #expect(prompts.last?.contains(previous.answer) == false)
        }

        @Test func searchesAsAskedIfRewritingFails() async throws {
            #expect(try await ask(.failure(.refused)).searched == ["Why is it bad?"])
            #expect(try await ask(.success("  ")).searched == ["Why is it bad?"])
            #expect(try await ask(.success("Coupling spreads changes.")).searched == ["Why is it bad?"])
            #expect(try await ask(.success(String(repeating: "a", count: 500) + "?")).searched == ["Why is it bad?"])
        }
    }
}
