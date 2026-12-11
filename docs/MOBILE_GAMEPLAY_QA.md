# Mobile gameplay pass — acceptance

This PR is development-only. Preserve the separately uploaded iOS 1.0.1 (100012); no signing, distribution, store changes, privacy changes, or backend deployment.

## Automated gate
- Swift package rules tests and unsigned iOS build; Android unit tests, debug APK, optimized AAB; board contrast QA; Neon API and SQL smoke tests (isolated service, not production).
- Preview matches a copied rules-engine move, never mutates the original, handles illegal moves, self-closing destinations, drawn/closed destinations, macro win, and ended games.
- The Android lessons replay legal histories; Swift mirrors both fixture histories. Replay turning points come from actual forced-to-free transitions.
- Delayed/older match snapshots cannot overwrite accepted moves; existing expected-moves server validation remains unchanged.

## Device acceptance (not satisfied by a build)
- Both themes, narrow phones, maximum text size, VoiceOver/TalkBack. Board remains visible in overview; Focus tap previews only; Play selected applies one legal move; verify mini-board lines and whole-match markers, last move, and explicit free choice.
- Opening, forced turns, closed destination, macro win and draw; all local modes. Inspect Focus then leave, undo, new game, let the AI play, change matches; old selections cannot submit. Verify offline save and duplicate taps.
- Fresh Android install: complete each lesson, restart, skip, replay via How to play. Verify local game, scores, achievements, and online state are untouched; no banner on practice screen. Preserve existing iOS tutorial.
- Two real Game Center accounts: your-turn count, invitations, resume, background/foreground, stale move, refresh, completed match and rematch; verify no unexpected reopening after returning to local game.
- Two Android installations: invite, join, actionable sorting, foreground refresh, stale/duplicate attempts, connectivity interruption during submission, ended game and new invitation (not an automatic rematch). Check one win credit and local game isolation.
- Android backend and Game Center are separate; no cross-platform match, new identity system, or push notification claim.

Manual AdMob consent-message coverage and Apple nutrition-label review are separate from this PR. Do not submit a store build without owner approval.

## Local targeted verification (Dec 11, 2026)
Compiled the unchanged Swift and Kotlin core rule/preview sources and Android lesson fixtures copied from GitHub and checked against their exact blob SHAs. Independent seeded harness exercised 128 complete games per platform, 69,443 legal previews each (61,176 forced; 7,840 free; 427 terminal including 61 draws), with identical counts and both lesson histories passing. This is not a substitute for complete CI or real-device UI testing.

## Native UI acceptance automation
- iOS: XCUITest in the existing visual QA workflow uses the actual ContentView with isolated DEBUG-only local storage. Normal and dark accessibility-large text; preview-only, commit once, ordinary board tap, forced board disabled controls, foreground return and relaunch persistence. XCResult includes screenshots. Existing contrast captures remain.
- Android: Compose instrumentation on an isolated virtual phone; narrow 320 dp / 1.8x text and dark appearance, normal light appearance, previews and explicit commits, stale/cancelled selection, one-tap play, all three practice lessons, and skip. Uses production composables without ads, account sign-in or production API access.
- These tests verify native UI interactions, not actual assistive-technology announcements or real Game Center / Android two-guest acceptance. Results must be read back at the candidate head.
