# Gloss PRD

Dec 17, 2026 · Ayaan

## Overview

Gloss is an iOS app that answers questions about your own documents entirely on-device, and cites every answer to the exact page it came from. You import lecture PDFs, slide exports, photos of notes and papers. Gloss indexes them locally and answers with Apple’s on-device Foundation Models: no account, no API key, no server.

**Problem.** Course material is spread across dozens of PDFs and slide decks. Finding what the prof actually said means searching file by file. Cloud tools can do it, but they send your files off the device and need a connection.

**Pitch.** Ask your notes. Get the answer and the page it came from. Nothing leaves your phone.

## Goals and non-goals

**Goals**

- Answer natural-language questions about imported documents, fully offline, with citations to file and page.
- Never show a fabricated citation: every citation maps to a chunk that retrieval actually returned.
- Say “not in your notes” when retrieval finds nothing relevant, instead of guessing.
- Measure quality with an eval harness that reports retrieval and answer metrics on a fixed question set.
- Index a 300-page course pack in under 2 minutes on an iPhone 15 Pro (initial target, to validate in M1).

**Non-goals for v1**

- Cloud models, accounts, sync or sharing.
- Parsing PPTX, Keynote or DOCX. Users export slides to PDF.
- Guaranteed accuracy on handwriting.
- Open-ended chat. Follow-up questions work, but every answer still comes from the user’s documents and cites them.
- Layouts tuned for iPad or Mac. They run, but aren’t optimized.

## Users and use cases

The primary user is a university student with a semester’s worth of course material on their phone. Secondary users are researchers and anyone with a pile of reference PDFs.

- **Exam prep:** “What did Lecture 9 say is the weakness of plain Diffie-Hellman?”
- **Research:** “Which of these papers report end-to-end latency under 200 ms?”
- **Lookup:** “When is the CIS3700 project due?”, answered from the syllabus.
- **Verification:** tap a citation to see the exact page with the passage highlighted.
- **Search without generation:** jump to the most relevant passages when you’d rather read than get a summary.

## v1 functional requirements

**Library**

1. **FR-1** Import PDF, PNG, JPEG, HEIC, TXT and Markdown files from the Files picker, and images from the Photos picker.
2. **FR-2** Group documents into collections, such as one per course. A question can be scoped to one collection or to all of them.
3. **FR-3** Show each document’s indexing status and progress. If the app is killed partway through indexing, it resumes on next launch.
4. **FR-4** Deleting a document removes its file, pages, chunks and vectors.
5. **FR-5** Skip duplicates: an import whose SHA-256 matches an existing document is not indexed again.

**Ask**

6. **FR-6** A chat-style screen with a question box. Questions and answers stay in one thread, a follow-up such as “why?” can build on the previous answer, and starting a new chat clears that context. The answer streams in, with inline citation chips like [1] [2] and a source list below showing file name and page.
7. **FR-7** Tapping a citation opens the source at that page with the cited passage highlighted.
8. **FR-8** If nothing clears the relevance gate, show “Couldn’t find this in your notes” and the three closest passages.
9. **FR-9** Search-only mode returns ranked passages without generating an answer.
10. **FR-10** Keep a local history of chats. A chat can be reopened and continued, and chats can be deleted one at a time or all at once. Replies that were stopped or failed aren’t kept.

**System**

11. **FR-11** Check whether Foundation Models is available. If it isn’t (ineligible device, Apple Intelligence turned off, model still downloading), say why and fall back to search-only mode.
12. **FR-12** A Debug screen with index stats (documents, chunks, database size) and retrieval settings (chunk size, top-k, thresholds).

## Platform, stack and constraints

Gloss targets iOS 27 and is built with Xcode 27. It uses Apple frameworks throughout, plus one third-party dependency (GRDB).

| Area | Choice |
| --- | --- |
| Minimum OS | iOS 27. Generation also needs an Apple Intelligence-capable device. |
| UI | SwiftUI with Observation (`@Observable`) |
| Language | Swift 6, strict concurrency. Indexing runs in an actor. |
| Text extraction | PDFKit, plus Vision text recognition for image-only pages and photos |
| Sentence splitting | NaturalLanguage `NLTokenizer` |
| Embeddings | NaturalLanguage `NLContextualEmbedding`, mean-pooled, behind an `Embedder` protocol so a Core AI model can replace it later |
| Storage | SQLite through GRDB.swift: FTS5 for keyword search, vectors stored as Float32 BLOBs |
| Vector math | Accelerate (vDSP) brute-force cosine similarity |
| Generation | Foundation Models framework: `LanguageModelSession`, `@Generable`, streaming |
| Tests | Swift Testing |

**Constraints**

- The app itself makes no network calls. The only downloads are OS-managed model assets (the embedding model’s `requestAssets()` and the Apple Intelligence model).
- No analytics, crash-reporting or ad SDKs.
- The on-device model has a small context window, so every prompt must fit a configurable token budget (see Pipeline design).

## Architecture

The app target holds only SwiftUI and wiring. All logic lives in a local Swift package, GlossKit, so it can be tested without the simulator and reused by a macOS eval CLI.

```
Gloss/
├── AGENTS.md
├── CLAUDE.md -> AGENTS.md
├── docs/PRD.md
├── Gloss.xcodeproj
├── Gloss/                      # app target
│   ├── App/                    # entry point, dependency container
│   ├── Features/Library/       # collections, import, indexing status
│   ├── Features/Ask/           # question box, streamed answer, citations
│   ├── Features/Reader/        # PDFView with highlight
│   └── Features/Settings/      # debug stats and tuning
├── Packages/GlossKit/
│   ├── Package.swift
│   ├── Sources/
│   │   ├── GlossCore/          # models, IDs, shared protocols
│   │   ├── GlossIngest/        # extraction, OCR, cleanup, chunking
│   │   ├── GlossEmbed/         # Embedder protocol + NLContextualEmbedding impl
│   │   ├── GlossIndex/         # GRDB store, migrations, FTS5, vector cache
│   │   ├── GlossRetrieve/      # hybrid search, RRF, relevance gate
│   │   ├── GlossAnswer/        # prompt builder, FM session, citation validation
│   │   └── gloss-eval/         # macOS CLI that runs the eval set
│   └── Tests/
└── Evals/
    ├── questions.json
    ├── corpus/                 # gitignored, local course material
    └── results/
```

| Module | Depends on | Key types |
| --- | --- | --- |
| GlossCore | none | `DocumentID`, `ChunkID`, `Citation`, `Embedder`, `Generator` |
| GlossIngest | Core | `TextExtractor`, `OCRService`, `Chunker`, `PageCleaner` |
| GlossEmbed | Core | `NLContextualEmbedder` |
| GlossIndex | Core, GRDB | `GlossStore`, `VectorCache` |
| GlossRetrieve | Core, Index, Embed | `HybridRetriever`, `RetrievalResult` |
| GlossAnswer | Core, Retrieve | `PromptBuilder`, `FoundationModelGenerator`, `CitationValidator` |

`Embedder` and `Generator` are protocols, so tests use deterministic fakes and never touch the real models.

## Pipeline design

The pipeline has seven stages. Indexing runs the first four once per document. Asking runs the last three for each question.

1. **Ingest.** For each PDF page, take `PDFPage.string`. If it has fewer than 20 non-whitespace characters, render the page at 2x and run Vision text recognition (accurate level, language correction on). Images go straight to OCR. TXT and Markdown are split at headings into pseudo-pages.
   - Cleanup: collapse whitespace, rejoin words hyphenated across line breaks, and drop header and footer lines that repeat on more than half the pages.
   - Store each page’s cleaned text with its document ID, page number and whether it was OCR’d.
2. **Chunk.** Split sentences with `NLTokenizer`. Pack sentences into chunks of about 250 tokens (hard max 350), overlapping by one sentence.
   - In v1 a chunk never crosses a page boundary, so every citation points to exactly one page.
   - Store character offsets into the page text so the reader can highlight the passage.
   - Estimate tokens with the framework’s token-count API if one is available. Otherwise use characters ÷ 4.
3. **Embed.** Detect the dominant language with `NLLanguageRecognizer` and load the matching `NLContextualEmbedding`, calling `requestAssets()` first.
   - Truncate input to the model’s maximum sequence length, read at runtime. Mean-pool the token vectors, L2-normalize, and store as Float32.
   - Store the model identifier and revision with every vector. A mismatch triggers re-embedding.
4. **Store.** GRDB with an FTS5 external-content table over chunk text (`unicode61 remove_diacritics 2`). On the first query of a collection, load its vectors into one contiguous `[Float]` matrix and cache it until the collection changes.
5. **Retrieve.**
   - Vector search: embed the question, then run a vDSP matrix-vector product for cosine similarity and take the top 20.
   - Keyword search: an FTS5 BM25 query for the top 20.
   - Take the keyword matches in order, then fill what’s left with vector matches, and keep the top 5 (configurable). The original plan was reciprocal rank fusion (k = 60). In the M4 experiments it pushed better keyword matches out of the top 5, so it’s now only an option in `gloss-eval`.
   - Relevance gate: if the best cosine score is below the threshold and BM25 returns nothing, treat the question as not found. Set the threshold from the M2 eval baseline.
6. **Answer.** Build the prompt: instructions, then the sources labelled S1 to S5, each with a header like `Lecture 7.pdf, p. 14`, then the question.
   - If the prompt is over the token budget, drop the lowest-ranked source until it fits.
   - Start a fresh `LanguageModelSession` per question, prewarm it when the Ask screen appears, and stream a `GlossAnswer`.
   - For a follow-up, first rewrite it as a standalone question using the previous question and answer, then retrieve with that. Sources are retrieved again for every question, and earlier answers are never cited as a source.
7. **Check names and numbers.** The model sometimes answers from memory and cites an unrelated page. If the question names something that no source mentions, treat it as not found without asking the model. If the answer contains a name or number that no source contains, label it “No supporting source”.
8. **Validate citations.** Discard any label that isn’t in the set of sources sent. Map the remaining labels to chunk, document, page and offsets. If the answer has text but no valid citations, label it “No supporting source” and show the retrieved passages underneath.

The structured output type:

```swift
@Generable
struct GlossAnswer {
    @Guide(description: "True if the sources do not state the answer to the question.")
    var notFound: Bool

    @Guide(description: "Answer in 1 to 4 sentences, using only the sources. Empty if notFound is true.")
    var answer: String

    @Guide(description: "Labels of the sources that support the answer, such as S1 or S3.")
    var citations: [String]
}
```

`notFound` comes first because the model fills in the fields in order. When it came last, the model had already written an answer, often from memory, and rarely took it back.

Instructions to the model, in summary: answer only from the sources; cite every claim with source labels; if the sources don’t answer the question, set `notFound` and leave `answer` empty; never use outside knowledge.

## Data model

One SQLite database at `Application Support/gloss.sqlite`. Original files are copied to `Application Support/Files/<documentID>.<ext>`. Schema changes go through GRDB migrations only.

| Table | Key columns | Notes |
| --- | --- | --- |
| collection | id, name, createdAt | One per course or topic |
| document | id, collectionId, title, fileName, kind, sha256, pageCount, status, errorMessage, importedAt, indexedAt | `status` is one of queued, extracting, embedding, ready, failed |
| page | id, documentId, number, text, isOCR | Cleaned page text |
| chunk | id, documentId, pageId, pageNumber, ordinal, text, charStart, charEnd, tokenEstimate | Offsets are into `page.text` |
| chunk_fts | text | FTS5 external content on `chunk` |
| embedding | chunkId, modelId, modelRevision, dimension, vector | `vector` is a Float32 BLOB |
| question_log | id, chatId, collectionId, question, answerJSON, createdAt | Local history only. `answerJSON` holds the answer and the ids of its passages, not their text |

Deleting a document cascades to its pages, chunks, FTS rows and embeddings, and removes the copied file. Answers already in the history stay, without their citations of that document.

## Evaluation plan

Every retrieval or prompt change is judged by the eval report, not by eye. The `gloss-eval` macOS CLI runs the same GlossKit code as the app against a fixed question set and writes a dated report.

**Eval set.** `Evals/questions.json` holds about 100 items. Roughly 20% are unanswerable from the corpus, so refusals get tested too.

```json
{
  "id": "cis3760-014",
  "collection": "CIS3760",
  "question": "What are the three types of coupling covered in week 5?",
  "answerable": true,
  "expected": [{ "file": "Week5.pdf", "page": 12 }],
  "notes": ""
}
```

Follow-up questions add `"follows": "<id>"`, naming the question they build on. They only count towards answer metrics, which `gloss-eval --answers` reports. That needs a Mac with Apple Intelligence turned on.

**Corpus.** Real course material lives in `Evals/corpus/` and is gitignored. A small set of openly licensed PDFs is checked in so the eval runs on a clean clone.

| Metric | Definition | v1 target |
| --- | --- | --- |
| Recall@5 | Share of answerable questions with an expected page in the top 5 | 0.85 or higher |
| MRR | Mean reciprocal rank of the first expected page | Track only |
| Citation validity | Share of shown citations that point to a retrieved chunk | 100% |
| Citation correctness | Share of answers citing at least one expected page | 0.75 or higher |
| Not-found accuracy | Unanswerable questions refused, plus answerable ones not wrongly refused | 0.80 or higher |
| Unanswerable refused | Share of unanswerable questions refused. Not-found accuracy hides this: with one unanswerable question in five, never refusing scores 0.80 | Track only |
| Answer latency | p50 and p95, question to complete answer, on an iPhone 15 Pro | p50 under 3 s |
| Index throughput | Pages per minute | Track only |

Targets are a starting point and get revised once the M2 baseline exists.

**Reports.** Each run writes `Evals/results/<date>-<git short sha>.json` and a Markdown table comparing it with the previous run.

**Experiments to run and record:** vector only vs BM25 only vs hybrid; chunk sizes of 150, 250 and 400 tokens; top-k of 3, 5 and 8.

Apple’s Evaluations framework is worth trying for the answer-quality checks. The custom runner stays the source of truth for retrieval metrics.

## Privacy, security and App Store

Gloss collects no data, and its App Store privacy label is “Data Not Collected”.

- No networking code and no third-party SDKs other than GRDB.
- The database and copied files use `NSFileProtectionCompleteUntilFirstUserAuthentication`, so indexing can continue in the background after the first unlock.
- Ship a `PrivacyInfo.xcprivacy` manifest that declares no tracking and lists required-reason APIs used, such as file timestamps and UserDefaults.
- Users import their own material, and the app has no way to share it with anyone else.
- Before submission, check that the name “Gloss” is available on the App Store. If it’s taken, use a subtitle such as “Gloss: Ask Your Notes”.

## Milestones

Work goes in six milestones, built and reviewed one at a time. A milestone is done only when its acceptance criteria pass.

| Milestone | Scope | Done when |
| --- | --- | --- |
| M0 Setup | AGENTS.md and symlinks, Xcode project, GlossKit package with empty modules, GRDB added | App launches to an empty Library; `swift test` passes in GlossKit |
| M1 Ingest and index | Import, extraction, OCR, cleanup, chunking, embeddings, storage, progress UI, Debug stats | A 300-page PDF indexes and resumes after the app is killed; chunker and cleanup have unit tests |
| M2 Retrieval | Hybrid search, RRF, relevance gate, search-only mode, Reader with highlight, `gloss-eval` retrieval metrics | Search returns passages, tapping opens the highlighted page, and the eval report shows Recall@5 and MRR |
| M3 Answers | Foundation Models integration, `GlossAnswer`, prompt budget, citation validation, not-found flow, availability fallback, streaming, then follow-up questions | Citation validity is 100% in the eval report, including on follow-up questions, and the app falls back cleanly when the model is unavailable |
| M4 Tuning | Run the experiments from the evaluation plan and pick defaults | README has a results table, and the defaults meet the v1 targets or the gaps are documented |
| M5 Polish | Empty and error states, Dynamic Type, VoiceOver labels on citations, app icon, privacy manifest, chat history | A TestFlight build is uploaded |

## Later versions and open questions

**v2 candidates**

- Generate flashcards and practice questions from a collection.
- App Intents: “Ask Gloss” in Siri and Shortcuts, and documents in Spotlight.
- A Share extension for importing from other apps.
- Model-based reranking of the top 20 before the top 5 are picked.
- A custom embedding model through Core AI, if the eval shows `NLContextualEmbedding` is the bottleneck.
- iPad split view, with the reader beside the answer.

**Open questions**

- [x] What relevance threshold to use. Set it from the M2 baseline. The baseline showed that every unanswerable question has some keyword match, so the gate as specified never refuses, and similarity alone barely separates the two groups (0.82–0.92 unanswerable, 0.86–0.95 answerable). Decision: keep the gate as specified, let the model’s `notFound` handle refusals in M3, and revisit the gate in M4. M4 left the gate alone and added the names and numbers check instead.
- [ ] What the on-device model’s context window is in iOS 27. Confirm it and set the default token budget. The app reads the window at runtime and by default gives the prompt all of it except 600 tokens kept for the answer. macOS 26.6 reports 4,096 tokens. An iPhone on iOS 27 hasn’t been checked.
- [ ] Is `NLContextualEmbedding` good enough, or is a Core AI embedder worth the size? On the M4 eval, vector search alone finds an expected page for 39% of questions, against 89% for keyword search, and merging the two makes results worse. It isn’t good enough to lead. Whether another embedder is worth it depends on questions that share few words with the documents, which the eval set has too few of.
- [ ] Should the index be in iCloud backups, or rebuilt from the files after a restore?
- [ ] Are collections required, or optional with an “All documents” default?
