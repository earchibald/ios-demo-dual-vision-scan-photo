# Where-Is-It Inventory — Design Checkpoint

**Date:** 2026-07-06
**Status:** CHECKPOINT — product decisions locked with user; architecture chosen *conditionally*; full section-by-section design review NOT yet done. Resume on the build workstation (iOS 27 dev env) — see "Resume Here" at the bottom.

## Vision

Evolve the dual-vision scanner MVP into a fully-featured household inventory app. Core loop: point the phone at stuff, the app figures out *what it is* and *where it's going*, files it instantly, and makes corrections one tap. Containers (boxes, fridge, freezer, bins, pouches — arbitrarily nested) are first-class, each addressable by printable QR label, photo, or typed name. Finding and pantry management both matter.

Design pillars (user's words): **FAST and CORRECT**, easy/quick correction when identification is insufficient, deterministic before agentic, local agentic before cloud agentic, seamless flow.

## Locked Product Decisions (user-confirmed 2026-07-06)

1. **Users & sync:** Me + household members — shared inventory from day one. This drives the storage architecture.
2. **Data model:** One unified tree. Everything is a Node: House > Garage > Shelf B > Blue Bin > Ziploc. A "container" is any node that can hold things; items are leaves. QR codes attach at any level. Infinite nesting.
3. **Scope:** **Full pantry management in v1** — quantities, units, expiration dates, low-stock/expiry notifications, consume/restock actions. Not just a finder.
4. **Capture flow:** Auto-commit + undo window. Captures file instantly into current location context with a ~5s inline banner (tap to edit, swipe to discard). Low-confidence identifications escalate to a quick-confirm card instead of auto-committing.
5. **Location context:** Sticky last-in is the default mode — context stays where last set until changed; dims and asks for a confirming tap after long inactivity. Scanning any container QR switches context instantly, always. Best-guess (smart) mode ships as opt-in. Configurable in settings.
6. **AI ladder:** All-Apple: deterministic → on-device (Vision + FoundationModels) → **Apple Intelligence cloud (Private Cloud Compute)**. User explicitly wants Apple's cloud, NOT third-party cloud. See SDK verification below — PCC access is the open question.
7. **QR labels:** Configurable-size PDF/PNG via share sheet. Presets: 2×2" thermal, 1×1" mini, Avery-style multi-container sheet PDF. QR + container name + optional icon. No printer SDKs.
8. **Platforms:** iPhone only in v1.

## Architecture (CONDITIONAL — re-verify on iOS 27 SDK first)

**Chosen: Approach A — Core Data + NSPersistentCloudKitContainer + CKShare.**

- Proven household-sharing path (`NSPersistentCloudKitContainer.share()`, Apple sample code exists).
- SwiftUI throughout; a repository layer keeps `NSManagedObject` out of views and preserves a SwiftData exit ramp.
- Rejected: SwiftData + CKSyncEngine (weeks of hand-built sync infrastructure, highest correctness risk); SwiftData private-sync-now/share-later (defers the day-one sharing requirement, live-data migration risk).

**⚠️ This choice was made against the iOS 26.5 SDK on the design Mac (no iOS 27 SDK installed there).** Two facts gated it and MUST be re-verified on the workstation's iOS 27 SDK before any code:

```bash
# 1. Does SwiftData now support CKShare / shared databases?
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
grep -o -iE "share|CKShare|sharing|participant" \
  "$SDK/System/Library/Frameworks/SwiftData.framework/Modules/SwiftData.swiftmodule"/*.swiftinterface \
  | sort | uniq -c | sort -rn
# 26.5 result: essentially nothing (1 stray "share"). If iOS 27 shows real sharing API → REVISIT: prefer SwiftData over Core Data.

# 2. Does FoundationModels expose a Private Cloud Compute / server model to apps?
grep -o -iE "privateCloud|cloud|server|remote" \
  "$SDK/System/Library/Frameworks/FoundationModels.framework/Modules/FoundationModels.swiftmodule"/*.swiftinterface \
  | sort | uniq -c | sort -rn
# 26.5 result: nothing — on-device SystemLanguageModel only. If iOS 27 exposes a PCC-backed model → it becomes the cloud rung.
```

**Cloud rung is a pluggable protocol regardless** (`CloudIdentifier`), default-off. If iOS 27 exposes PCC → that's the implementation. If not → existing `AnthropicService`/`VisionAgentClient` stays as an optional, settings-gated implementation (or debug-only), swapped out when Apple ships PCC access.

## Data Model Sketch (not yet user-reviewed)

Single entity tree, roughly:

```
Node
  id: UUID                    // stable, encoded in QR payloads
  kind: .space | .container | .item     // space = room/area (no QR required), container, leaf item
  name: String
  parent: Node?               // nil = root ("House")
  children: [Node]
  codes: [Code]               // QR payloads, UPC/EAN barcodes bound to this node
  photos: [Photo]             // capture thumbnails + reference photos (photo-recognition anchor)
  quantity: Decimal?  unit: String?
  expiry: Date?               // pantry management
  notes: String?
  events: [Event]             // .added .moved .consumed .restocked — audit + "last seen"
  createdAt / updatedAt / lastSeenAt
```

- QR payload scheme: `whereisit://node/<UUID>` (+ optional universal link for share/deep-link).
- Consume/restock are Events mutating quantity — history preserved, syncs cleanly via CloudKit.
- Photo-recognition of containers: reference photos embedded via Vision feature prints; match against candidates deterministically-ish before any generative step.

## Identification Pipeline (tiers, in order — first confident answer wins)

1. **Deterministic:** QR → exact node match (instant context switch or item recall). Barcode → local UPC cache hit → known product. Exact-text/name match on typed or dictated input.
2. **On-device deterministic-ish:** Vision framework — barcode/text detection (already via DataScannerViewController), object classification, feature-print similarity vs known item/container photos.
3. **On-device agentic:** FoundationModels `@Generable` structured extraction — name/category/quantity/expiry from a photo + OCR text + dictated utterance. (See `foundation-models-on-device` skill when implementing.)
4. **Cloud agentic (pluggable, per decision 6):** PCC when available; settings-gated fallback otherwise.
5. Every tier feeds the same **magic best guess** path: result + confidence → auto-commit (high) or quick-confirm card (low).

## Capture Screen Wireframe (draft, not yet user-reviewed)

```
┌─────────────────────────────┐
│ ◉ Kitchen > Fridge      ⌄  │  ← sticky context chip (tap = tree picker,
│                             │     scan container QR = instant switch)
│                             │
│      LIVE CAMERA            │  ← always-on DataScanner: barcodes/QR
│      (full bleed)           │     auto-detected continuously
│                             │
│   ┌─────────────────────┐   │
│   │ ✓ Frozen peas → Fridge│ │  ← undo banner (5s): tap=edit, swipe=discard
│   └─────────────────────┘   │
│                             │
│ [ Aa text ]  ( ◉ )  [ 🎤 ]  │  ← text field | shutter (no-code photo ID) |
└─────────────────────────────┘     hold-to-dictate
```

Tabs (draft): **Capture** (home) · **Browse** (tree + search) · **Pantry** (expiry/low-stock) · **Settings**.

## Not Yet Designed / Open Items

- Browse/search, node detail, pantry, and label-print screen wireframes — not reviewed.
- Undo-window duration, inactivity threshold for context dimming, confidence thresholds — tune during build.
- CKShare UX: one household share at root vs per-subtree shares (recommend: single root share).
- Notification design for expiry/low-stock.
- FoundationModels prompt/@Generable schema design.
- What happens to the existing `AnthropicService`, `ProductLookupClient` (upcitemdb) — likely keep UPC lookup as deterministic tier 1; Anthropic becomes the gated cloud-rung stub.

## Resume Here (on the build workstation)

1. Run the two SDK verification greps above against the real iOS 27 SDK. If SwiftData gained sharing → flip Approach A to SwiftData-native; if PCC is exposed → wire it as the cloud rung.
2. Resume `superpowers:brainstorming` at step "Present design in sections": walk the user through data model, pipeline, each screen's wireframe, storage/sharing, label generation — section by section with approval.
3. Then `superpowers:writing-plans` for the implementation plan. Do not start coding before that.
