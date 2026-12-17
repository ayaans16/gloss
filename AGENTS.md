## Commit messages

Use Conventional Commits: `type(scope): summary`

- Types: feat, fix, docs, chore, build, refactor, test, perf, ci
- Scope is the area touched, e.g. `feat(api):`, `fix(cli):`, `build(deps):`
- Summary: lowercase, imperative mood ("add", not "added"), no trailing period, under ~72 chars
- Body (optional): explain why, wrapped at 72 chars
- Never add Co-Authored-By trailers or any AI attribution
- Don't add PR numbers like (#12); GitHub appends those on squash merge

When I ask for a commit message, give me the message only. Don't run git commit.

## Project

Gloss is an on-device iOS app that answers questions about your documents and cites the page each answer came from.

`docs/PRD.md` is the source of truth for scope, architecture and milestones.

Build and test:

- App: `xcodebuild -project Gloss.xcodeproj -scheme Gloss -destination 'generic/platform=iOS Simulator' build`
- Package: `cd Packages/GlossKit && swift test`

Layout:

- `Gloss/`: app target, SwiftUI and wiring only (`App/`, `Features/`)
- `Packages/GlossKit/`: all logic
  - `GlossCore`: models, IDs, `Embedder` and `Generator` protocols
  - `GlossIngest`: extraction, OCR, cleanup, chunking
  - `GlossEmbed`: `NLContextualEmbedding` embedder
  - `GlossIndex`: GRDB store, FTS5, vector cache
  - `GlossRetrieve`: hybrid search, rank fusion, relevance gate
  - `GlossAnswer`: prompts, generation, citation validation
  - `gloss-eval`: macOS CLI that runs the eval set
- `Evals/`: question set, local corpus (gitignored), results
