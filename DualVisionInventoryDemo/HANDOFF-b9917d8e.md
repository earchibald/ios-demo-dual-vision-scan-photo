# Session Handoff — Inventory App Design Checkpoint

## Objective

Turn the dual-vision scanner MVP into a fully-featured, household-shared inventory app: unified nested container tree (QR/photo/text-recognized containers, printable QR labels), a zero-tap capture loop (camera + dictation + sticky location context, auto-commit with undo), full pantry management (quantity/expiry/consume/restock), all-Apple AI ladder (deterministic → on-device → Apple cloud). We are mid-**brainstorm** (superpowers flow): decisions locked, design doc checkpointed, section-by-section design review NOT done, no implementation started.

## Decisions Made

All user-confirmed 2026-07-06 — do not re-litigate. Full detail in `docs/superpowers/specs/2026-07-06-inventory-app-design.md` (committed, 37babcb).

1. Household sharing day one (drives storage choice).
2. One unified tree — everything is a Node; containers are nodes that hold; items are leaves; QR at any level.
3. Full pantry management in v1 (not finder-only).
4. Auto-commit + ~5s undo banner; low-confidence → quick-confirm card.
5. Sticky last-in location context default; container-QR scan always switches instantly; smart mode opt-in.
6. AI ladder is all-Apple; the cloud rung means Apple Intelligence / Private Cloud Compute, NOT third-party. Cloud rung is a pluggable protocol, default-off.
7. QR labels: preset-size PDF/PNG via share sheet (2×2", 1×1", Avery sheet). No printer SDKs.
8. iPhone-only v1.
9. Architecture: **Approach A — Core Data + NSPersistentCloudKitContainer + CKShare**, SwiftUI views behind a repository layer. CONDITIONAL — see Next Actions #1.

## Current State

- Repo clean, on `main`. New commit 37babcb adds the design checkpoint spec. Code itself is untouched MVP (live DataScanner barcode/QR + Claude vision fallback + tap-to-enrich UPC lookup, in-memory store only).
- Brainstorm checklist position: context ✓, clarifying questions ✓, approaches ✓ (A chosen conditionally), **design-section review pending**, spec is a checkpoint not a final spec, writing-plans not started.
- Critical: the design Mac only had the **iOS 26.5 SDK** (no iOS 27). The architecture choice leaned on two 26.5 facts: SwiftData has no CKShare/sharing API, and FoundationModels exposes no PCC/cloud model to apps. Both may be different on iOS 27.

## Next Actions

1. On this (build) workstation, run the two SDK verification greps in the spec's "Architecture" section against the real iOS 27 SDK. If SwiftData gained sharing → switch Approach A to SwiftData-native. If FoundationModels exposes a PCC/server model → wire it as the cloud rung (else keep the existing `AnthropicService` as a settings-gated stub).
2. Re-invoke `superpowers:brainstorming` and resume at "Present design in sections": walk the user through data model, identification pipeline, each screen wireframe (capture-screen draft is in the spec; browse/pantry/detail/label screens not designed), storage/CKShare UX (recommend single root share), notifications. Get approval per section.
3. Update the spec from checkpoint → final, self-review, have the user review it.
4. Invoke `superpowers:writing-plans`. Do NOT write implementation code before the plan exists.

## Must-Know Context

- User explicitly corrected me once: "cloud agentic" always meant Apple's PCC, never Anthropic/BYO-key. Don't reintroduce third-party cloud as a default.
- Builds happen ONLY on this workstation; the previous Mac was design-only. Don't trust its SDK conclusions — re-verify.
- User's priorities, verbatim spirit: FAST and CORRECT, one-tap correction, deterministic before agentic, local before cloud, seamless.
- Existing `ProductLookupClient` (upcitemdb) stays as a deterministic tier; `AnthropicService`/`VisionAgentClient` future is an open item in the spec.
- Superpowers brainstorming HARD-GATE applies: no scaffolding/code until design approved and writing-plans done. `foundation-models-on-device`, `swiftdata-pro`, `swiftui-expert-skill` skills are available and relevant at implementation time.
- Project uses XcodeGen (`project.yml`); regenerate with `xcodegen generate` after file adds.
