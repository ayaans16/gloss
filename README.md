# Gloss

Gloss answers questions about your own documents and cites the page each answer came from. Everything happens on the device: there is no account, no server and no networking code.

- Import PDFs, images, text and Markdown files. Scans are read with OCR.
- Ask in a chat, with follow-up questions. Tapping a citation opens the page with the passage highlighted.
- Pick up an earlier chat from the history, which stays on the device.
- If your documents don't have the answer, Gloss says so and shows the closest passages.
- On devices without Apple Intelligence, Gloss shows the matching passages instead of a written answer.

The spec is in [docs/PRD.md](docs/PRD.md).

## Results

`gloss-eval` runs the same code as the app over 481 pages of public domain PDFs. 100 questions measure search, and those plus 10 follow-ups measure answers. About a fifth can't be answered from the documents.

| Metric | First version | Now | Target |
| --- | --- | --- | --- |
| Expected page in the top 5 | 0.762 | 0.875 | 0.85 |
| Shown citations that point to a retrieved passage | 1.000 | 1.000 | 1.000 |
| Answers that cite an expected page | 0.674 | 0.759 | 0.75 |
| Not-found accuracy | 0.918 | 0.973 | 0.80 |
| Unanswerable questions refused | 0.682 | 0.909 | |
| Unanswerable questions answered with a citation | 5 of 22 | 1 of 22 | |
| Time to a complete answer, median | 1.6 s | 1.7 s | 3 s on an iPhone 15 Pro |

Measured on 22 December 2026 on an M5 Pro Mac with macOS 26.6. The full reports are in [Evals/results](Evals/results).

### Experiments

Share of questions with an expected page in the top 5, by search method and chunk size:

| Chunk size | Vector only | Keyword only | Hybrid (RRF) |
| --- | --- | --- | --- |
| 150 tokens | 0.425 | 0.838 | 0.762 |
| 250 tokens | 0.388 | 0.887 | 0.762 |
| 400 tokens | 0.312 | 0.887 | 0.750 |

Passages given to the model, with 250-token chunks and keyword-led search:

| Passages | Answers that cite an expected page | Median time |
| --- | --- | --- |
| 3 | 0.667 | 1.4 s |
| 5 | 0.756 | 1.7 s |
| 8 | 0.814 | 2.5 s |

What came out of them:

- **Keyword matches come first, and vector matches fill what's left.** Merging the two pushed better keyword matches out of the top 5, even with keyword ranks weighted five times higher (0.825). Subtracting the mean vector made vector search worse, and stemming made no clear difference.
- **Chunks stay at 250 tokens.** 400 found as many pages, but ranked them slightly lower.
- **The model gets 5 passages.** 8 gives better answers, but probably takes more than 3 seconds on a phone.
- **Names and numbers are checked in code.** The model sometimes answers from memory and cites an unrelated page. A question that names something no passage mentions is refused, and an answer with a name or number that no passage contains is labelled "No supporting source".

### Known gaps

- The names and numbers check was designed after reading the questions it is scored on. On 16 new unanswerable questions, 10 were refused, 3 were labelled "No supporting source" and 3 were answered with a citation. It can't catch a made-up answer that has no names or numbers in it.
- The questions may share more words with the documents than real ones would, which favours keyword search.
- Answer times haven't been measured on an iPhone.

## Build and test

Gloss needs Xcode 27 and runs on iOS 27.

```sh
xcodebuild -project Gloss.xcodeproj -scheme Gloss -destination 'generic/platform=iOS Simulator' build
cd Packages/GlossKit && swift test
```

Run the eval from the root of the repository. `--answers` needs a Mac with Apple Intelligence turned on, and takes about four minutes.

```sh
swift run --package-path Packages/GlossKit -c release gloss-eval --answers
swift run --package-path Packages/GlossKit -c release gloss-eval --answers --no-report --questions Evals/unseen-unanswerable.json
```
