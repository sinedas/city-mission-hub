# Photo result notice (snackbar card, design B)

**Created**: 2026-12-10
**Status**: Done: committed in `fa30a19` (city-alert `prod2`, pushed), checked on a device (owner, 2026-12-11). Two small /verify findings not fixed (§8)
**Priority**: Medium — today's message dims the screen and covers the map sheet and the task buttons; no deadline
**Input**: "reikia padaryti ir šį funkcionalumą" (Storybook `Design/PhotoResultNotice`, variant B). Owner 2026-12-10: texts change to title + detail + points; **no auto-hide**, closes with ✕ and by swipe.

## 1. Goal

When a photo has been checked (task photo or extra photo) while the player is on the map or inside another task, show the result as a small card that does not dim the screen and does not cover the main buttons. It sits right above the bottom area of the screen the player is on, closes with ✕ or a swipe, and never hides by itself.

## 2. What exists today (checked in code, 2026-12-10)

**The message**
- `components/GlobalNotificationManager.tsx`: a module-level queue (`showNotification(message)`), mounted once in `app/_layout.tsx:246`. One message at a time; after a close the next one appears after 500 ms (`:51`).
- `components/TaskNotification.tsx`: a `Modal` with a 30% dark backdrop and a white card with one sentence and ✕. It closes by a tap on the backdrop or on ✕ (`onPress` on the whole overlay). **No timer and no swipe** anywhere in either file.
- It covers the bottom of the screen, i.e. the map's task sheet and the task's buttons (the owner's complaint, 2026-12-01).

**Callers (all pass one finished sentence)**
- `app/task/[id].tsx:367`: photo result when the player already left the task; `tasks.photoTaskCompleted` / `tasks.photoTaskFailed`.
- `hooks/usePhotoValidationAutoResume.ts:193`: same texts, from the map screen (`app/index.tsx:39`).
- `hooks/useArchiveSlotPolling.ts:73,90` (mounted globally, `app/_layout.tsx:107`): `archive.notifyFailed` / `notifyScored` / `notifyPeople` (with emoji).
- `hooks/useArchivePhotoCapture.ts:41,78,90`: `archive.needGps`, `archive.notifyFailed`.
- No test references these keys (grep of `__tests__`).

**The bottom areas**
- Map: `TaskMarkerSheet` (`components/TaskMarkerCallout.tsx:267`) is an absolute-fill container with `justifyContent: 'flex-end'` and the white sheet inside; in landscape a floating card bottom-left. It is rendered by `NativeMapView.tsx:578`. The map is a singleton (`GlobalMapView`) that **stays mounted with opacity 0** behind the task, camera and pause screens (`components/GlobalMapView.tsx`, `isVisible` = game running and `pathname === '/'`). So the map's sheet can exist while another screen is on top.
- Task: `TaskLayout` (`components/task/TaskLayout.tsx:80-173`) = `KeyboardFrame` > scroll > pinned actions bar (`styles.pinnedActions`). `KeyboardFrame` (`components/task/KeyboardFrame.tsx`) lifts the bar above the keyboard on both platforms. `TaskLayout` is used only by `TaskActiveScreen`. Other task screens (`TaskStartScreen`, `TaskSuccessScreen`, `TaskFailedScreen`, `TaskValidatingScreen`) have their own layouts (not read in detail).

**Libraries.** `react-native-gesture-handler ~2.28.0` is a dependency, but it is used only inside `ZoomableImage`, which wraps itself in `GestureHandlerRootView` (no root view at the app root: `app/_layout.tsx`). React Native's own `PanResponder` + `Animated` need neither.

**Accessibility today.** No `announceForAccessibility` / live region for these messages (`accessibilityLiveRegion` is used once, `MissionStartScreen.tsx:425`).

**Mock** (`components/task/design/PhotoResultNoticeMocks.tsx`, worksheet `PhotoResultNotice.worksheet.stories.tsx`): card with a disc (green ✓ / light red ✕ / camera), title (1 line), detail (2 lines), points on the right, ✕. Not wired into the app.

## 3. Changes

### Texts: i18n in lt, en, pl, ru

One sentence becomes title + detail + points. Draft Lithuanian (owner to confirm, §7 Q3):

| Case | Title | Detail | Points |
|---|---|---|---|
| Task photo ok | Nuotrauka įvertinta | task name | +3 tšk. |
| Task photo failed | Nuotrauka netiko | task name | — |
| Extra photo scored | Papildoma nuotrauka | Įvertinta – ačiū už įdomų objektą! | +2 tšk. |
| Extra photo, people in frame | Kadre buvo žmonių | Nuotrauka ištrinta, taškas už pastangą | +1 tšk. |
| Extra photo not scored | Papildoma nuotrauka | today's `notifyFailed` text without the emoji | — |
| No GPS for an extra photo | Papildoma nuotrauka | today's `needGps` text | — |

New namespace `photoNotice` (titles, details, `points: "+{points} tšk."`). The points come from the outcome, not from the text (the "+2" / "+1" above are samples). The old keys `tasks.photoTaskCompleted`, `tasks.photoTaskFailed` and `archive.notify*` / `needGps` are removed once nothing uses them. The close label reuses the existing `common.close` ("Uždaryti", `lt.ts:310`; to verify it is in all four locales).

### App: `city-alert` (`prod2`)

1. **Notice store** (replaces the module-level queue). Structured notices: `{ id, tone: 'success' | 'failed' | 'archive', title, detail, points? }`. `showPhotoResult({ taskName, points, passed })`, `showArchiveResult(...)` and a plain `showNotice(...)` build them from i18n, so callers stop passing sentences. One shown at a time, the rest queued, next one after a short gap (§7 Q2).
2. **Card** `components/PhotoResultNotice.tsx` from the mock's `NoticeCard`: ✕ button (label `common.close`, hit slop for a 44 dp target), swipe down, left or right to dismiss (`PanResponder` + `Animated`; the direction that moved more decides; it closes when the drag passes a threshold or the fling is fast that way, otherwise it springs back; never up). The title is `Typography.xl` (18), larger than the detail. **No timer.**
3. **Where it sits: slots in the bottom areas, not an overlay with fixed offsets.** A `NoticeSlot` component renders the current notice. Slots are placed:
   - map: in the same column as the task sheet, directly above it (inside `TaskMarkerSheet`'s container, so it follows the sheet's height and the landscape card), and at the bottom of the map when no sheet is open;
   - task: in `TaskLayout`, between the scroll area and the pinned actions, inside `KeyboardFrame` (so it rises with the keyboard);
   - everywhere else: a host in `app/_layout.tsx` (replaces `GlobalNotificationManager`), absolute at the bottom above the safe-area inset.
   Only one slot renders the notice: each mounted slot registers with a priority (task 2, map 1, host 0) and only the highest renders. The map registers **only while it is visible** (`GlobalMapView` `isVisible`), because it stays mounted behind other screens. When the player moves from the map into a task, the same notice moves to the task slot.
4. **Delete** `TaskNotification.tsx` and `GlobalNotificationManager.tsx` after the callers are switched.
5. **Accessibility.** On show: `AccessibilityInfo.announceForAccessibility(title + detail)` (iOS) and `accessibilityLiveRegion="polite"` on the card (Android). ✕ is the accessible way to close (swipe is not).
6. **Text size.** Title and detail use the `TextStyles` tokens, no fixed heights; with a large system font the card grows and the detail may take more lines (check with the Storybook "Teksto dydis" toolbar).
7. **Storybook.** After building, the worksheet's B column shows the real component; add a story per tone.

### Backend, data, web, manager

No change.

## 4. Tests

**Unit** (offline, vitest):
- Store: one shown at a time, queue order, dismiss shows the next after the gap, no timer (advance fake timers 60 s: still shown).
- Slot priority: highest registered wins; unregistering hands the notice to the next; the map slot is inactive while not visible.
- Swipe rule as a pure function (`swipeDismissal({dx, dy, vx, vy})`): below threshold springs back, past it or a fast fling dismisses (down, left, right), the dominant direction decides, an upward drag never dismisses, a fling against the drag does not.
- Card: ✕ calls dismiss; accessibility label; points hidden when none; the title is larger than the detail.
- Builders: success with points, failed, archive scored / people / failed / needGps give the right title, detail and points.
- i18n: the four locales have the same `photoNotice` keys (an existing locale-parity test covers new keys if present: check).

**Device check** (new build):
- Map, sheet open: the card sits right above the sheet, the sheet button stays tappable; ✕ and swipe down close it; it stays until closed (wait > 1 min).
- Map, no sheet: card at the bottom.
- Inside a task with the keyboard open: the card sits above the buttons and rises with the keyboard.
- Two photos finishing close together: second card after the first is closed.
- Notice shown, then open a task from the map: it moves to the task screen.
- Landscape map with a sheet: the card does not cover the sheet.
- Screen reader: the result is read out.
- Extra photo (camera / album) and the other task screens (start, success, failed, validating): the host fallback at the bottom; it may cover a button, closing it with ✕ or a swipe must work there too.

## 5. Decisions

- 2026-12-01: variant B (card above the bottom sheet / task buttons, no dimming, no action, no tap on the card) — A covered the HUD, the dimmed overlay covered the main buttons.
- 2026-12-10: texts change from one sentence to title + detail + points (owner).
- 2026-12-10: **no auto-hide**; closes with ✕ and by swipe (owner). A result is not lost when the player looks away or the app is in the background.
- 2026-12-10: swipe down, left or right (owner asked for sideways too, after trying the card); the title is larger (18 instead of 16, owner).
- 2026-12-10 (assumption): `PanResponder` + `Animated`, no new dependency and no root `GestureHandlerRootView` needed.
- 2026-12-10 (assumption): extra-photo errors (`notifyFailed`, `needGps`) use the same card, title "Papildoma nuotrauka", tone `archive` without points.
- 2026-12-10: only the map and `TaskLayout` get a slot; every other screen (task start / success / failed / validating, camera, album, mission and end screens) uses the fallback host at the bottom. It may cover a button there, which is accepted because ✕ and a swipe always close it (owner).
- 2026-12-10: one at a time with a short gap (300–500 ms) before the next card; no replacing (owner agreed to the recommendation).
- 2026-12-10: texts confirmed; back button not intercepted (owner).
- 2026-12-10 (assumption): a notice is not persisted; if the app is killed while one is shown or queued, it is gone (as today). Pending photo jobs are still restored by the existing code.

## 6. Considered and not pursued

- Auto-hide after ~6 s (the worksheet's first idea): owner chose none.
- One global overlay with measured offsets: needs every screen to report its bottom height and the keyboard height; the slots follow the layout for free.
- `react-native-gesture-handler` for the swipe: needs a `GestureHandlerRootView` around the notice; `PanResponder` is enough for one drag.
- A tap on the card to open the task or the transformed photo: decided out for now (the marker already shows the result); may come later.

## 7. Open questions

None open. Decided 2026-12-10: the Lithuanian texts of §3 as drafted (owner); the Android back button keeps its normal meaning and does not close the card (owner, recommendation accepted).

## 8. Built

2026-12-10, `city-alert` `prod2`, uncommitted:
- New: `store/useNoticeStore.ts` (queue, 400 ms gap, no timer, slot registry), `utils/photoNotice.ts` (content builders, `show*` helpers, `shouldDismissSwipe`), `utils/announce.ts`, `components/PhotoResultNotice.tsx` (card, ✕, swipe down with `PanResponder`, fade-in, screen reader announcement), `components/NoticeSlot.tsx` (priorities host 0, map 1, task 2), `components/NoticeHost.tsx` (fallback at the bottom, `app/_layout.tsx`).
- Slots: `TaskMarkerSheet` takes a `notice` above the sheet (landscape: sheet width and left margin), `NativeMapView` also draws one at the bottom when no sheet is open and registers it only while the map is shown (`isUserLocationLive ?? isGameActive`); `TaskLayout` has one between the scroll area and the pinned buttons, inside `KeyboardFrame`.
- Callers switched: `app/task/[id].tsx`, `hooks/usePhotoValidationAutoResume.ts`, `hooks/useArchiveSlotPolling.ts`, `hooks/useArchivePhotoCapture.ts`.
- Removed: `components/TaskNotification.tsx`, `components/GlobalNotificationManager.tsx`, i18n keys `tasks.photoTaskCompleted/Failed`, `archive.notifyScored/notifyPeople/notifyFailed` (`archive.needGps` stays: the album hint uses it). New `photoNotice` namespace in lt, en, pl, ru.
- Storybook: worksheet story "5. Įdiegta kortelė (B)"; its "Dabartinis" column keeps the old sentence as a literal.
- Tests: store (queue, gap, no timer, double dismiss, slot priority), builders and swipe rule, card (✕, no timer, announcement, swipe), slot (priority, disabled map, hand-over).
- Checks: `npx vitest run` offline with the network block, 196 files passed (`hrefLinksValidation`, which fetches external links, left out); `tsc` 107 errors = HEAD; eslint 0 errors on the touched files.
- Left: device check (§4); en / pl / ru wording is mine and not reviewed by a native speaker; other task screens use the bottom fallback (decided), look at what it covers.
- 2026-12-10 (after trying it): title 16 → 18 (`Typography.xl`); swipe also left and right (`swipeDismissal` replaces `shouldDismissSwipe`); tests and the worksheet row updated; offline suite 198 files passed, `tsc` 106, eslint clean.
- 2026-12-11: committed in `fa30a19` and pushed; checked on a device (owner). Still open from /verify 2026-12-10 (small, not fixed): the map `NoticeSlot` has two parents (sheet / no sheet), so the card re-mounts (fade + screen-reader re-announce) when a task marker is tapped; the notice queue is not cleared on game reset.
