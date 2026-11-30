# Stage 7.2 — horizontal chord library

Status: **PARTIAL: UI/code/local verification complete; hosted voicing/import and browser visual/touch acceptance blocked**.

## Display and editor

The supplied image is the orientation reference. All chord views now draw a real horizontal grid: string index 0 is E (6) at the top, index 5 is e (1) at the bottom; frets ascend right-to-left by default. Flip changes only the x mapping. It never reverses the arrays, changes fingers/base fret, transposes notes or sends a direction flag to the API.

String names and X/O sit in a fixed **right-hand rail**, outside the scrolling board. They remain aligned to the six string rows when flipped, zoomed or horizontally scrolled. Flutter uses a scale-down label fit to retain the whole label at narrow widths. React keeps a measured SVG board plus a pinned HTML rail. Both use the same coordinate contract (`shared/fretboard.mjs` and its Dart counterpart) verified against shared coordinate fixtures; the original vertical painters were replaced, not rotated or retained as a second chord renderer.

Admin full view defaults to 1–12, with 4/5/6-fret windows, region navigation and horizontal scrolling. Touch cells are at least 48 px in editor mode; Enter/Space and arrow keys address physical string/fret targets. X/O, finger selection, barre creation/edit/removal, base fret, manual inputs and Undo/Reset share one physical-state history. Save remains disabled for invalid pitches/fingers/barres; disabled/saving SVG controls cannot mutate the form. Removing a barre does not silently fix repeated fingers: the validator explains what still needs correction.

The Admin list has root/quality filters, enharmonic search and voicing counts when the normalized relation exists; counts are **unknown**, not fabricated as zero, while schema is unavailable. Creating a new identity is under Advanced Management. Selecting an existing chord prioritizes adding/editing its voicings; default selection, notes and ordering use the existing DTO/RPC. Flip/window/scroll state is not persisted.

Compact uses five relevant absolute frets. Flutter Chord Detail can switch full/window views and flip. Library, Song chord lookup, Lesson Player and Practice reuse the same Flutter ChordDiagram; all React previews delegate to the same horizontal component. No Song/Auth/Progress business logic or Practice scheduler changed.

Compatibility: existing API/model supports `-1` mute, `0` open and historical absolute frets up to 24. This stage does **not** clamp or rewrite old values to 12. New interactive board cells cover 1–12. Existing values above 12 receive a warning; Flutter Detail's “Vùng thế bấm” and compact renderer can display their actual saved region. Base fret/window are not pixel coordinates. Importing only 1–12 data is a separate review boundary below.

## Manifest review — no hosted import

Source remains `supabase/review/data/stage7_1_chord_import.json`: 180 identities / 188 voicings, all passing the existing pitch/finger validator and no duplicate identity/physical voicing within each identity. Audit found **159 within 1–12, 29 above 12**, leaving 27 source identities without a 1–12 voicing. Wide stretches, two-barre forms and ergonomics remain human-review items, not certified playability.

`supabase/review/data/stage7_2_chord_audit.json` records the original hash, every voicing, fret-range/duplicate/pitch results and ergonomic review flags. `tool/review_horizontal_fretboard.mjs --check` verifies it and the shared JS/Dart coordinate fixture.

A **separate proposed revision**, `supabase/review/data/stage7_2_chord_frets12.proposed.json`, retains all 180 identity keys/IDs and 188 voicings, with 29 proposed physical corrections. These use octave-lowering/open-string refingering where physically possible or named alternative root-string templates; every result is within 1–12 and passes the same constituent-note, finger, barre and fret-window validator. Corrected entries receive new UUIDs and record their source voicing IDs; they are not instructions to overwrite existing Admin entries. `tool/propose_chord_frets12.mjs --check` verifies all entries and same-identity duplicates. **Human ergonomic review is still required.**

The original manifest and original import SQL were not changed or executed. No SQL wired to the revised manifest is enabled. Do not run the old import expecting the proposed revision: it still contains the original 29 high-fret entries. Approval for schema does not approve either data import. Future approved import must resolve existing names/aliases to existing IDs, preserve C and every Admin-edited row, skip matching physical shapes and remain idempotent.

## Readonly hosted evidence / runtime boundary

GET-only probe confirmed project `tegpwgotenoqisbwigqv`, **7 existing identities**: C, G, Am, Em, D, F, G/B; all current defaults validate. `chord_voicings` still returns 404/PGRST205 and the save-voicing RPC is absent from OpenAPI. Counts for normalized hosted voicings are UNKNOWN. No RPC was invoked; no hosted migration, seed, account, permission, gate or data change occurred. Catalog confirmation/application is still the operator's approved workflow. Earlier preflight assumptions of exactly one C have now drifted; do not apply an old release without a fresh baseline review. No SQL file was changed in this task.

Backend/Admin/Flutter local HTTP endpoints returned 200. Flutter Edge runner was restarted to load the new code, and reached the debug service/main entry. Only the verified old Flutter runner was stopped; Edge profiles, localStorage, IndexedDB and offline queues were not deleted. Browser inventory had no connected surface, so direct visual/pointer/touch acceptance on Edge and Android is **BLOCKED**, not inferred from HTTP or widget tests. No valid Admin write session was used for hosted save/reload acceptance.

Manual URLs: Flutter `http://localhost:8080/#/chords`; Admin `http://127.0.0.1:5173/#/chords`. Verify the provided-image orientation, pinned labels while scrolling/flipping, keyboard/touch targeting, save/reload in authorized test data after schema approval, and Practice sequence/actual audio separately.

## Verification and changed files

- Targeted Backend: 23 distinct tests pass across chord/library/MVP groups, including count relation/fallback behavior; no full suite.
- Targeted Admin: 41 distinct tests pass across chord editor, horizontal board, library, content-editor and lesson consumers. Save/reload test uses intercepted HTTP and confirms exact fret/finger arrays after flipping; it is not hosted evidence.
- Targeted Flutter: 38 distinct tests pass across shared coordinates, horizontal views at 360/390/768/1200px, Library/Practice routing, Lesson Player and Metronome consumers. Analyze and Web compilation passed. No audio runtime/Android claim.
- Backend/Admin typecheck/build passed. Original schema/import generators and new audit/revision generators are checked without execution.

New shared files: `shared/fretboard.mjs`, `shared/fretboard.d.mts`; `admin/src/components/HorizontalFretboard.tsx`, `ChordFretboardEditor.tsx`; `lib/features/chords/models/fretboard_geometry.dart`; `admin/tests/horizontal-fretboard.test.tsx`, `test/horizontal_fretboard_test.dart`, `test/fixtures/fretboard_coordinates.json`; `tool/review_horizontal_fretboard.mjs`, `tool/propose_chord_frets12.mjs`; the two review JSONs and this document.

Modified: `admin/src/pages/Chords.tsx`, `admin/src/components/LessonPreview.tsx` (shared preview only), `admin/src/styles.css`; Flutter `lib/features/chords/widgets/chord_diagram.dart`, `chord_diagram_painter.dart`, `chord_lookup.dart`; Backend `backend/src/services/library.service.ts` (read-only count DTO), `backend/tests/chords-stage71.test.ts`. No migration, seed SQL, source manifest, save RPC or application gate changed. No deploy/commit/push.
