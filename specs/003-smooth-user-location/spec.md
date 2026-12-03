# Smooth User Location on the Mission Map Specification

**Feature Branch**: `003-smooth-user-location`
**Created**: 2026-10-12
**Status**: Done — the core (Kalman smoothing `utils/userLocationSmoothing.ts`, heading `utils/userHeading.ts`, `utils/throttleLatest.ts`) was carried into the native map's player dot (`utils/playerIndicatorController.ts`, `components/PlayerIndicator.tsx`) and released in prod2; the Leaflet / WebView parts were dropped with the move to native maps (005). (status updated 2026-12-03)
**Priority**: Medium
**Input**: User description: "Smooth, Google-Maps-like user location on the mission map (city-alert mobile, Leaflet WebView). Today the blue dot is removed and re-created on each update every 2 s, raw GPS fixes up to 20 m accuracy are shown unfiltered, leading-edge throttle drops early fixes, no accuracy circle, no heading, and updates are injected even when the map is hidden. Scope: glide between positions, accuracy-aware smoothing (display only), accuracy circle, never drop the latest fix, heading cone (compass when standing, GPS course when walking), stop sending location to the hidden map. Not a Google Maps migration. Motivation: jumpy dot observed testing in Prague old town." — "tikrai norėtųsi kaip Google Maps, kai viskas slenka taip gražiai po biskį"

---

## 1. Primary User Story

As a **player walking a geo mission in a dense old town**, I want my position on the mission map to move smoothly and steadily and to show which way I am facing, so that I can tell at a glance where I am and which street to take, without the dot jumping around.

## 2. Details

**Problem:** During testing in Prague's old town the blue position dot on the mission map jumped noticeably. Causes found in the current app (2026-10-12):
- The dot is deleted and redrawn at each update (every ~2 s), so it teleports instead of moving (`city-alert/utils/mapTemplate.ts:723`).
- Positions are shown exactly as reported, with errors of up to 20 m. In narrow streets between tall buildings the GPS signal reflects off walls, so 10–20 m jumps are normal there.
- A position that arrives "too early" is discarded rather than delayed, so the dot lags and then jumps (`city-alert/components/WebMapView.tsx:236`).
- There is no indication of how precise the position is and no indication of direction.
- Positions are still sent to the map while it is hidden (a task is open), which is wasted work.

The position data itself is already of the same quality Google Maps gets: the app uses the phone's fused location source (verified in `expo-location`: high-accuracy priority, 1 s interval on Android). The gap to Google Maps is in how the position is **presented**, so this feature improves presentation on the existing map and does not migrate to another map product.

**Requirement Conflicts:** Requirement conflict check completed — no conflicts found (checked against `specs/001-fixed-task-ring`, `specs/002-persist-current-mission-only` and `specs/main` on 2026-10-12).

## 3. Workflow

**Business Workflow:**
- Step 1: Player starts a geo mission and opens the map → their position appears as a blue dot with a translucent accuracy circle and, when direction is known, a direction cone.
- Step 2: Player walks → the dot glides continuously toward each new position. Random jumps are damped, and the cone points in the walking direction.
- Step 3: Player stops at a junction and turns the phone → the cone follows the phone's facing direction (compass).
- Step 4: Player opens a task → the map is hidden. Position and direction stop being sent to it and the compass stops.
- Step 5: Player returns to the map → the dot appears at the latest position immediately (no glide from an old spot), then continues smoothly.
- Step 6: GPS stops updating for a while (building, underpass) → the dot stays blue at the last position with its accuracy circle; no separate "stale" look (Clarification R3-Q1).

**Test Cases / Acceptance Scenarios:**
- **TC-1:** Glide — Given a new position 8 m from the shown one, when it arrives, then the dot moves there continuously over about 1 s, with no instant jump.
- **TC-2:** Retarget mid-glide — Given the dot is gliding, when another position arrives, then the dot changes course toward it without a jump or a restart from the old position.
- **TC-3:** Jitter damping — Given the player stands still and fixes scatter within ~15 m, then the shown dot stays within a few metres of its average position.
- **TC-4:** Walking lag — Given the player walks at normal pace in a straight line, then the shown dot is never more than ~3 s behind the reported position.
- **TC-5:** Snap on large jump — Given a new position more than ~50 m from the shown one, or arriving after a gap of more than ~10 s, then the dot moves there at once (no slow glide across the map).
- **TC-6:** Latest position kept — Given two positions arrive less than 2 s apart, then the later one is still shown once the 2 s interval has passed.
- **TC-7:** Accuracy circle — Given a position with reported accuracy R, then a translucent circle of radius R is drawn around the dot, and it follows the dot's movement.
- **TC-8:** Direction while standing — Given the player is not moving and the phone reports a facing direction, then the cone points that way and turns smoothly as the phone turns.
- **TC-9:** Direction while walking — Given the player walks faster than ~1 m/s, then the cone follows the walking direction.
- **TC-10:** Direction precision — Given the direction is reported as imprecise, then the cone is shown wider. When precise, it is narrower.
- **TC-11:** No direction — Given the phone cannot provide any direction, then no cone is drawn and the dot still works.
- **TC-12:** ~~Stale position turns grey~~ — **Withdrawn** (Clarification R3-Q1). Given no new position for a long time, the dot keeps its normal blue look and accuracy circle.
- **TC-13:** Hidden map — Given a task screen (or any non-map screen) is open during a mission, then no position or direction updates are sent to the map and the compass is off.
- **TC-14:** App in background — Given the app goes to the background, then the compass is off. It resumes when the app returns and the map is visible.
- **TC-15:** Return to map — Given the player returns to the map after a hidden period, then the dot is placed at the latest position immediately and then behaves as in TC-1.
- **TC-16:** Gameplay unaffected — Given the dot shows a smoothed position, then task distance checks, entering task zones, the "I'm here" check and extra-photo coordinates keep using the actual GPS positions, exactly as today.
- **TC-17:** Virtual missions — Given a mission that does not use location, then no dot, circle or cone is shown and no compass is used (as today).
- **TC-18:** Map not following — Given the player walks, then the map view itself does not move. Only the 📍 button recenters it, as today.

**Edge Cases:**
- **Position worse than 20 m:** shown as today's fallback rules dictate (good position preferred), with a correspondingly large accuracy circle; smoothing weighs it weakly.
- **First position on a mission or after return to map:** placed directly, without a glide from nowhere (TC-15).
- **📍 button with a fresh fix:** the dot moves to that fix (glide or snap per TC-1/TC-5) and the map recenters as today.
- **Zooming or panning during a glide:** the dot stays on its geographic position at every zoom level, with no drift or lag during the zoom animation.
- **Compass interference** (cars, metal, magnetic phone cases): the cone may be wrong; it is shown wide when reported imprecise. No calibration prompt (Clarification R1-Q2).
- **No fixes and then a large jump** (leaving a building): the dot snaps to the new position (TC-5).
- **Phone turned to landscape** (the map screen allows rotation): the cone still points where the top of the screen points (Clarification R3-Q2).

---

## 4. Requirements

**Requirement Documents:**
- No BRD/Jira/Confluence/Figma. Requirements come from the stakeholder dialogue (Clarifications), field observation in Prague, and code inspection on 2026-10-12.

**Functional Requirements:**
- **FR-001**: The mission map MUST show the player's position as one continuously moving dot that glides to each new position over about 1 s, instead of jumping. {Source: User, ID: N/A}
- **FR-002**: When a new position arrives during a glide, the dot MUST continue smoothly toward the newest position. {Source: AI/Specify, ID: N/A}
- **FR-003**: The shown position MUST be smoothed so that random jumps are damped. More precise positions pull the dot more strongly than imprecise ones. {Source: User, ID: N/A}
- **FR-004**: Smoothing MUST be balanced: the shown dot is at most ~3 s behind the real position while walking, and scatter while standing is reduced to a few metres. {Source: Clarification R1-Q3, ID: N/A}
- **FR-005**: The dot MUST jump directly to a new position when it is more than ~50 m away or arrives after more than ~10 s without updates. {Source: AI/Specify, ID: N/A}
- **FR-006**: Smoothing MUST affect the display only. All gameplay decisions (task distances, zones, "I'm here" check, extra-photo coordinates, analytics) MUST keep using actual GPS positions as today. {Source: User, ID: N/A}
- **FR-007**: A position MUST NOT be discarded for arriving early. The latest position MUST be shown when the update interval allows. {Source: User, ID: N/A}
- **FR-008**: A translucent accuracy circle with the reported accuracy as its radius MUST always be shown around the dot and move with it. {Source: Clarification R1-Q5, ID: N/A}
- **FR-009**: A direction cone MUST be shown whenever a direction is available: the walking direction when moving faster than ~1 m/s, otherwise the phone's compass direction. {Source: Clarification R1-Q2, ID: N/A}
- **FR-010**: The cone width MUST reflect direction precision (wider when imprecise). The cone MUST turn smoothly, and no calibration prompt is shown. {Source: Clarification R1-Q2, ID: N/A}
- **FR-010a**: The cone MUST be a beam from the dot's centre outward (Google/Apple Maps style), not an arrow inside or replacing the dot. The dot with its white border is drawn on top of the cone. The cone is translucent, fades with distance from the dot, and is roughly 3–4 dot radii long. Approximate width: ~30–40° when precise, up to about a half circle when imprecise. It is drawn below task markers. {Source: Clarification R2-Q1, ID: N/A}
- **FR-011**: Direction updates MUST be limited to about 4 per second and only when the direction changed by more than ~5°. {Source: AI/Specify, ID: N/A}
- **FR-012**: ~~The dot MUST turn grey when no new position has arrived for more than 30 s~~ — **Withdrawn** after the field test: grey was barely visible on the map, and the accuracy circle already shows uncertainty. {Source: Clarification R3-Q1, ID: N/A}
- **FR-017**: The direction cone MUST follow the top of the screen in every screen orientation the map allows (portrait and landscape). {Source: Clarification R3-Q2, ID: N/A}
- **FR-013**: While the map is not visible (task or other screen open, game paused) or the app is in the background, position and direction updates MUST NOT be sent to the map, and the compass MUST be off. {Source: User, ID: N/A}
- **FR-014**: On becoming visible again, the map MUST show the latest position immediately, without gliding from an outdated position. {Source: AI/Specify, ID: N/A}
- **FR-015**: The map view MUST NOT follow the player automatically. Recentering stays on the 📍 button only, as today. {Source: Clarification R1-Q1, ID: N/A}
- **FR-016**: Missions that do not use location MUST show no dot, circle or cone, and MUST NOT use the compass. {Source: AI/Specify, ID: N/A}

**Feature-Specific Non-Functional Requirements (NFRs):**
- **NFR-001**: The number of position messages from the app logic to the map MUST NOT increase versus today (at most one per ~2 s while the map is visible). Direction messages are bounded by FR-011.
- **NFR-002**: The dot's animation MUST run without noticeable stutter on mid-range Android devices and MUST NOT add work to the app's main logic thread beyond those messages.
- **NFR-003**: When the player is not moving and not turning, the map MUST do no continuous animation work (idle).
- **NFR-004**: Battery use during a 1-hour walking mission MUST NOT be noticeably higher than today. Verified by a side-by-side field test.

**Out of Scope:**
- **Map following the player / navigation mode** — Clarification R1-Q1; possible later feature.
- **Migration to Google Maps or another map product** — the gap is presentation, not data.
- **Snapping the dot to streets, camera-based positioning (Live View)** — not suitable for pedestrian old-town play.
- **Compass calibration prompt** — Clarification R1-Q2.
- **Changes to how GPS is requested** (frequency, accuracy level) and to gameplay location logic.
- **Other maps** (mission route preview etc.) — only the in-game mission map shows the player's dot today.

---

## 5. Deferred Decisions

- **Item:** Exact tuning values (glide duration ~1 s, snap distance ~50 m, gap ~10 s, walking threshold ~1 m/s, direction ~4/s and >5°). **Rationale:** starting values agreed in principle; final values need a field test. **Resolution phase:** Implementation (field test in an old town).
- **Item:** Exact visual values of the accuracy circle and cone (colours, opacity, sizes). **Rationale:** follow the Google-like look with the app's brand colours; the cone's form is decided (Clarification R2-Q1). **Resolution phase:** Planning.

---

## 6. Definition of Done

- FR-001 to FR-016 implemented and verified
- TC-1 to TC-18 covered by unit, integration and e2e tests (per coding standards). Smoothing, throttling and heading rules are unit-testable with recorded position sequences
- Edge cases handled and tested
- Field test on an Android device walking an old-town route: dot does not visibly jump, direction cone useful at junctions, no stutter, battery comparable to today (NFR-004)
- iOS sanity check (builds currently target Android, but behaviour must not break iOS)

---

## 9. UX Considerations

**User Interface Context:**
- **Primary user actions:** look at the map to see where they are and which way they face; tap 📍 to recenter.
- **User journey touchpoints:** in-game mission map during geo missions only.
- **Accessibility needs:** dot, circle and cone must stay distinguishable from task markers and the alert circle. 
- **Usability considerations:** the look should resemble the familiar Google/Apple Maps dot, so players read it without explanation.

**Design References:**
- Familiar convention: Google Maps / Apple Maps blue dot with accuracy halo and direction beam.

---

## 10. Integration Context

**External Systems:**
- **Phone location service:** provides positions with accuracy, walking direction and speed (already used).
- **Phone compass (direction sensor):** new. Provides facing direction and its precision. Business purpose: orientation at junctions. Used only while the map is visible and the app is in the foreground.

**Integration Constraints:**
- No new permissions beyond the location permission already requested. Direction is unavailable when location permission is denied, and then no cone is shown.

---

## 11. Feature-Specific Constraints

**FC-1:** Display only
- **Description:** The smoothed position is a visual aid; it must never feed game logic.
- **Impact:** the dot may briefly appear inside a task zone a few metres before the game agrees (or vice versa). Accepted.

### Feature-Specific Assumptions

**FA-1:** The phone's fused location already includes the platform's own urban corrections where available, so the remaining improvement is presentation. Validation: field test comparison against Google Maps on the same phone and route.

**FA-2:** The map runs in its own web view process, so animation there does not load the app's main logic thread. Validation: performance check during the field test (NFR-002).

---

## 12. References

**Project Context:**
- Constitution: `.ai_project_memory/constitution.md`, `.ai_project_memory/constitution-frontend.md`
- Architecture: `.ai_project_memory/architecture.md`

**Related Specifications / Docs:**
- `specs/002-persist-current-mission-only/spec.md` — reduces the per-GPS-update save cost; independent but complementary
- `city-alert/docs/ideas/ARCHIVE_PHOTO_FREEZE.md` — thread model (JS vs UI vs native) referenced in NFR-002

**Code touchpoints (for planning, verified 2026-10-12):**
- `city-alert/utils/mapTemplate.ts:723` (`updateUserLocation` removes and re-creates the marker), `:780` (`centerOnMyLocation`)
- `city-alert/components/WebMapView.tsx:236` (leading-edge throttle of location injection), `:526` (📍 high-accuracy request)
- `city-alert/constants/gameDefaults.ts:179` (`WEBVIEW_DEFAULTS.locationUpdateInterval` 2000 ms), `:155` (`accuracyThreshold` 20 m), `:163` (`gpsDistanceInterval` 1 m)
- `city-alert/components/GlobalMapView.tsx` (map kept mounted, hidden with opacity when not on the map screen)
- `city-alert/services/location.ts` (`watchPositionAsync`, Highest accuracy)
- `city-alert/app/index.tsx:221` (map centered once on first position)

---

## Clarifications

### Round 1 (2026-10-12)
- Q: Should the map follow the player while walking (navigation-style, until the player pans), or stay as today? → A: As today. Only the dot moves; 📍 recenters. (Follow mode explained: map pans to keep the player centred until a manual pan.)
- Q: When should the direction cone be shown? → A: Always when a direction is available; wide when imprecise; no calibration prompt.
- Q: Smoothing — stability vs responsiveness? → A: Balanced: ≤ ~2–3 s lag while walking, 10–20 m jumps reduced to a few metres.
- Q: What to show when GPS has not updated for a while (>30 s)? → A: Grey dot until a new position arrives. *(Superseded by R3-Q1.)*
- Q: When should the accuracy circle be shown? → A: Always (Google-like; small and barely visible when precise).

### Round 2 (2026-10-19)
- Q: What should the direction cone look like: a beam from the dot (Google/Apple Maps) or an arrow inside the dot (navigation style)? → A: Beam from the dot's centre outward, with the dot drawn on top. Only a widening beam shows that the direction is uncertain, which matters because compasses are often wrong in old-town streets. An arrow looks equally confident either way.

### Round 3 (2026-10-20, after the first field test)
- Q: The grey stale dot was barely visible on the map. Keep it? → A: No. The dot stays blue; the translucent accuracy circle around it already shows how uncertain the position is. FR-012 / TC-12 withdrawn.
- Q: The cone felt wrong after the map turned to landscape. → Finding: the map screen unlocks rotation (`app/index.tsx`), while the plan assumed portrait-only; the compass reports the phone's top edge. Decision: correct the cone by the screen rotation (FR-017).
- Q: The dot sometimes felt stuck — poor accuracy? → A: Not certain; test more before changing the display rule. Diagnostic logs added for the next field test (no behaviour change).
