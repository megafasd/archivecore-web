# Archive Core: web app (archivecore-web)

Part of **Archive Core**, a six-repo project (archivecore-bl-api, archivecore-sl-service, archivecore-web, archivecore-infra, archivecore-db-schema, archivecore-common-proto) cloned side by side in one folder; see [Get the code](https://github.com/megafasd/archivecore-infra#2-get-the-code).

Flutter web client of Archive Core. It talks only to the Business Layer (HTTP and server-sent events).

## Screens

How to use them, with screenshots: the [user guide](https://github.com/megafasd/archivecore-infra/blob/main/docs/USER-GUIDE.md).

- **Chat** (`/chat`, `/chat/:id`): conversation list, streaming answers with tappable `[n]` citations and source chips, per-chat attachments (shown on the message they were sent with; "N files" lists them all), a **correction card** under an answer when the message corrected a transcript or stated a fact about a file (the change marked in place; Save, Not this, Fix all, Save as note), and a **retrieved context** panel (search query, every candidate chunk with similarity, ranks and fused score, why it was or was not used, and real vs. estimated token counts).
- **Source viewer** (from a citation): plays the media from the chunk's timestamp, shows the keyframe and full text, and offers "Correct this text" and "Edit note" for anything the chat did not catch.
- **Knowledge base** (`/library`): drag-and-drop upload with live pipeline status, and a **chunk inspector** per file (`/library/:id`) with chunk text, approximate tokens, time ranges, keyframes, embedding preview, a player that seeks to a chunk, a note about the file, and a button to correct a chunk's text (for misheard transcripts).

## Notes

- Streaming uses `fetch_client`. The default browser HTTP client buffers the whole response, which would hold back server-sent events until the answer finished.
- State is Riverpod (`lib/state`); routing is go_router (`lib/app.dart`); API types are in `lib/api/models.dart`.
- The Business Layer URL is fixed at build time: `--dart-define=API_BASE=http://localhost:3000/rag/v1`.

## Run

```
flutter pub get
flutter run -d chrome --dart-define=API_BASE=http://localhost:3000/rag/v1
flutter test
```

In Docker (see `../archivecore-infra`), the image builds the web app and serves it with nginx on port 8080.
