# Flow — Agent Implementation Guide

**Flow** is a minimalist native macOS menu-bar Pomodoro app (Swift 6 + SwiftUI + AppKit + EventKit) built to protect deep flow states and honestly review where each day's time went.

## Non-Negotiable Invariants

1. **Read-Only High-Priority Reminders**: Query macOS Reminders via `EventKit` strictly read-only. Display only incomplete reminders with High priority (`1...4`). Never mutate, complete, create, or write back to Reminders.
2. **Zero Focus Interruption**: The floating mini capsule is a non-activating, always-on-top `NSPanel` visible across full-screen Spaces. Interacting with it or reaching `00:00` never steals focus, activates the app, or displays modal alerts.
3. **Flow-First Transitions & Honest Time**: Reaching `00:00` on focus plays a gentle synthesized chime, illuminates a calm breathing halo, records the completed session immediately, and counts up into Flow Overtime (`+00:01...`) until the user chooses to rest or finish. Focus and overtime count only awake Mac time (excluding system sleep); breaks follow real elapsed wall time. Multi-task sessions (1–3 parallel tasks) allocate seconds so their sum strictly equals real elapsed time (default even split + lightweight quick adjustment).
4. **Unified Motion & Accessibility**: Route every transition through `FlowMotion` tokens and honor `@Environment(\.accessibilityReduceMotion)` everywhere (removing `.move`, `.offset`, and `.scaleEffect` transitions, not just swapping easing curves).
5. **Keep only the latest app**: `build/Flow.app` is the sole retained application bundle. Package updates at that same path (embedding `Resources/AppIcon.icns`). For before/after comparisons, measure it before rebuilding and keep the logs, screenshots and hashes. Create XCTest hosts in a system temporary `.noindex` directory and unregister and remove them when the run ends, including on failure.

## Documentation Map

Read the relevant spec before implementing or modifying each area:

- **Product behavior, state machine, daily timeline, multi-tasking, copy, and UX rules** (states, durations, post-focus break adjustment, 1–3 task Reminders binding, daily timeline with ≥15m gap capture, ≥5m partial focus fragments, default-even + quick split allocation, Markdown copy, exact Chinese copy, 8 UX principles): read [`docs/product-spec.md`](docs/product-spec.md).
- **Motion language and state-transition choreography** (spring curves, digit rolling, hover quadrant expansion with deferred shrink, direct 1:1 drag + edge snap without window clipping, breathing halo, timeline transitions, split-bar drag, explicit Reduce Motion removals): read [`docs/motion-spec.md`](docs/motion-spec.md).
- **Module layout, Swift/AppKit architecture, and packaging** (`FlowCore` vs `Flow`, awake/wall `ClockReading`, `TimelineDomain`, `DailyTimelineStore`, `FlowStore` + `TimelineReviewStore`, `NSPanel` cross-app transparency + leaf-view CPU isolation, EventKit wrapper, audio synthesis, `Resources/AppIcon.icns`, `build-app.sh`): read [`docs/architecture.md`](docs/architecture.md).
- **Pre-handoff deliverables, verification evidence, and reviewer audit gates** (exact deliverables, 6 L1 command outputs, standalone Release before/after CPU, 10 L2 screenshots `01`–`10`, `raw/timeline-export.md`, P0 blockers, and L3 manual checks): read [`docs/review-checklist.md`](docs/review-checklist.md).

## Implementation Order & Done Criteria

1. Build/update `Package.swift` and `FlowCore` (pure `Foundation` + `CoreGraphics` only — zero `AppKit`/`SwiftUI`/`EventKit`/`AVFoundation` imports; pure `TimerEngine` with `ClockReading`, `TimelineDomain`, `CapsulePlacement`, `RemindersDomain`, `SettingsStore`, `DailyTimelineStore`, `FlowStore`, and `TimelineReviewStore`).
2. Write/update `FlowCoreTests` (`TimerEngineTests`, `FlowStoreTests`, `TimelineTests`, `RemindersAndSettingsTests`, `CapsulePlacementTests`) and confirm `swift test` and strict-concurrency clean builds pass with zero warnings or failures.
3. Implement/update `Flow` app target following the 4-layer dependency redlines and file-size bounds in `docs/architecture.md` (`Adapters/`, `Design/`, `App/`, `Views/` including `DailyTimelineView`, `TimelineEntryEditor`, `TimelineAllocationBar`) and package `build/Flow.app` (embedding `Resources/AppIcon.icns`) via `scripts/build-app.sh`.
4. **Early Real-Device Non-Interruption Gate** (verify on `build/Flow.app`): while typing inside a full-screen editor, let focus hit `00:00`, click pause/resume and drag the capsule, then resume typing without clicking the editor — keystrokes must still land in the original editor; click and scroll in the transparent area beside the capsule — the underlying editor must receive the very first event.
5. Deliver every artifact and gate in [`docs/review-checklist.md`](docs/review-checklist.md): all 6 L1 command outputs (tests/strict concurrency, release build, static redline + line-count scans, `AppIcon.icns`/plist/signing/sole-bundle check, standalone Release before/after 60s `idle` & `flowOvertime` CPU, `raw/timeline-export.md`), all 10 L2 real-app screenshots (`01`–`10`) in `build/verification/`, and `build/verification/验收报告.md` with clear L3 manual desktop steps.
