import Testing

@testable import GlossAnswer

@Suite struct GroundingCheckTests {
    let check = GroundingCheck(sources: [
        PromptSource(label: "S1", passage: passage(
            """
            At AAL3, reauthentication is needed every 12 hours. The six CSF 2.0 Functions include Respond.
            Budgets over $10,000 go to the SOC. Infrastructure as a Service (IaaS) leaves the customer in control.
            """,
            file: "NIST Guide.pdf"
        )),
    ])

    @Test(arguments: [
        "What do you need for ISO 27001 certification?",
        "What CVSS score makes a vulnerability critical?",
        "Which rocket launched Apollo 11?",
        "What are the steps of Six Sigma DMAIC?",
        "How does Kerberos issue tickets?",
    ])
    func noticesNamesTheSourcesNeverMention(question: String) {
        #expect(check.isAboutSomethingElse(question))
    }

    @Test(arguments: [
        "How often is reauthentication needed at AAL3?",
        "Which CSF 2.0 Function comes last?",
        "With IaaS, who is in control?",
        "What does the NIST guide say?",
        "What are the 3 types of coupling?",
        "Can I paste a password?",
        "What Is Module Coupling?",
        "WHAT IS COUPLING?",
        "Was misst die Kohäsion eines Moduls in der Softwaretechnik?",
        "",
    ])
    func leavesOtherQuestionsToTheModel(question: String) {
        #expect(!check.isAboutSomethingElse(question))
    }

    @Test(arguments: [
        "Every 12 hours.",
        "There are 6 Functions. Respond is one of them.",
        "Anything over 10000 dollars.",
        "It has to be done often.",
    ])
    func supportsAnswersMadeOfTheSources(answer: String) {
        #expect(check.supports(answer))
    }

    @Test(arguments: [
        "Every 24 hours.",
        "It was launched by the Saturn V rocket.",
        "SSH uses a secure protocol.",
    ])
    func doesNotSupportNamesAndNumbersFromElsewhere(answer: String) {
        #expect(!check.supports(answer))
    }
}
