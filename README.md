# Saldray: personal budget for iPhone

Saldray answers one question: how much is left to spend this month, and how much per day. You add expenses by voice, read a receipt from its QR code, or let automatic records such as Apple Pay purchases arrive for you to confirm.

**Status:** in App Store review, December 2026. [Website](https://saldray.demiocraft.pt)

| Home | Voice | Receipt |
|---|---|---|
| <img src="screenshots/en/01-home.webp" width="240" alt="Home"> | <img src="screenshots/en/02-voice.webp" width="240" alt="Entries by voice"> | <img src="screenshots/en/03-scan.webp" width="240" alt="Receipt read from its QR code"> |

| Movements | Analysis | Assistant |
|---|---|---|
| <img src="screenshots/en/04-transactions.webp" width="240" alt="Movements"> | <img src="screenshots/en/05-analysis.webp" width="240" alt="Monthly analysis"> | <img src="screenshots/en/07-assistant.webp" width="240" alt="Assistant"> |

The screens show example values. Portuguese versions are in [`screenshots/pt`](screenshots/pt).

## What it does
- **Budget pace:** the month's budget becomes a daily amount, and a ring shows whether you are ahead of or behind your pace.
- **Voice entries:** one sentence can hold several movements. For example, «Hoje gastei 42 euros no Continente e recebi 120 do freelance» becomes two movements.
- **Receipts:** Saldray reads the QR code printed on Portuguese receipts, with the date, the total and the merchant's tax number.
- **Automatic records:** payments arrive from a Shortcuts automation, and you confirm them in the app.
- **Savings and goals,** monthly analysis, Siri, and an optional assistant for questions about your spending.

## How it is built
- **App:** SwiftUI, SwiftData and Observation.
- **Sync:** each person's data syncs to their own iCloud through a private CloudKit database.
- **Local packages:** voice parsing, receipt QR codes, exchange rates and the money model are separate Swift packages, each with its own tests.
- **System features:** Speech, Vision and VisionKit, App Intents, StoreKit 2 and Foundation Models.
- **Backend:** Supabase Edge Functions for the subscription and the assistant. The server checks App Attest, applies per-user quotas and has a kill switch.
- **Website:** a static site with no JavaScript, built by small Python scripts.

## Code in this repository
| Folder | What it is |
|---|---|
| [`code/EntryParsing`](code/EntryParsing) | The Swift package that turns a sentence in European Portuguese or English into money movements. It uses deterministic rules only, with no AI, no clock and no network, and has 193 tests. Run `swift test` inside the folder (macOS 26 or later). |
| [`code/DesignSystem`](code/DesignSystem) | Three SwiftUI views from the app: the month ring, the pace status and the amount text. They use the app's private `MoneyKit` package, so they are here to read, not to build. |
| [`website`](website) | The source of the Saldray website: pages, partials and the Python build tools. |

The rest of the app and the server code are private. In an interview, I can show them and walk through them.

## My role
I made Saldray on my own: the product, the design, the iOS app, the backend and the website.

---
© 2026 Ivan Shvets (DemioCraft). All rights reserved. See [LICENSE](LICENSE).
