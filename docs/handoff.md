# NNS Charting App — Engineering Handoff (rev 2)

Fast-entry Nashville Number System chart editor. Flutter, touch first (phone +
tablet) with a keyboard-driven web equivalent.

**Design premise, unchanged:** charting happens in real time, often while a song
is playing. Every common operation must be one gesture. Nothing common may
require a menu, a dialog, or a mode switch. Naming and cleanup are deferred to a
second pass — the first pass is chords and bars only.

This revision replaces the original handoff. That document specified an app that
did not exist yet; this one describes the app that does, and says what is left.
Everything below is implemented and covered by tests unless explicitly marked
otherwise.

Still out of scope: lyrics, ChordPro import/export, audio playback, key
resolution to letter chords. The data model does not block any of them.

---

## 0. What changed since the original handoff

Read this section if you read the first document.

| Original | Now | Why |
|---|---|---|
| Single chart, no library | Library is the app's home; charts push on top | There was no way to keep more than one song, and no back destination |
| Both radial arcs at radius 80 | Marks at 80, qualities at 100 | Seven 38px targets on a 180° arc of radius 80 physically overlap |
| No gesture to change a charted degree | Swipe a charted chord sideways | Ranked the most likely source of frustration, and was |
| Accidentals could not combine with ring qualities | ♭/♯ are sticky toggles on the ring seam | `♭3maj7` is now one gesture |
| `timeSignature` reserved | Drives the beat cap and the sum warning | The hardcoded cap of 4 was wrong in 3/4 |
| `keySemitone` reserved | Key chip in the top bar, twelve-key picker | It is the first thing anyone asks at a rehearsal |
| `%` semantics undecided | Previous chord, uniformly | Previous-measure breaks the moment a bar holds two chords |
| Storage unspecified | `ChartRepository`, local implementation | Firestore implements the same interface |

---

## 1. Interaction model

### 1.1 The pad

Eight cells in a 4-column grid: `1 2 3 4 / 5 6 7 %`. Each number cell shows the
degree large and its default diatonic quality small beneath it.

| Degree | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|
| Default | maj | m | m | maj | maj | m | dim |

The `%` cell inserts a repeat token and has no hold behavior.

Everything the pad writes appends to the current bar, unless a charted chord has
been aimed at — see §1.4.

### 1.2 Pad gestures

| Gesture | Result |
|---|---|
| Tap | Insert degree with default quality |
| Swipe up | Insert with 7th (`7`, or `m7` if the degree defaults minor) |
| Swipe down | Insert with major/minor flipped |
| Swipe left | Insert with flat accidental |
| Swipe right | Insert with sharp accidental |
| Hold, then slide | Open the ring — see §1.3 |
| Hold, release on hub | Insert default, no modifier |
| Right-click (desktop) | Open the ring immediately, no hold delay |

Thresholds are live sliders on the settings page: hold 360 ms, swipe 18 px.
**They are still guesses.** Nobody has tuned them on real hardware with a song
playing, and that remains the single most valuable hour anyone could spend on
this app.

Implemented by `GestureShell` ([lib/widgets/gesture_shell.dart](../lib/widgets/gesture_shell.dart)),
shared by the pad and by charted chords. `Listener` with raw pointer events plus
a manual `Timer`, not `GestureDetector` — long-press callbacks stop reporting
movement once the press fires, and the ring needs every move for the duration of
the hold. A `Listener` also never enters the gesture arena, so a chord inside a
scroll view still scrolls.

### 1.3 The ring

One long-press opens a single ring around the pressed cell. The hub shows a live
preview of the chord being built and acts as cancel.

- **Upper arc, radius 100 — quality:** `sus4 maj7 m7 7 6 9 dim`, ordered so `7`
  sits at 12 o'clock.
- **Lower arc, radius 80 — mark:** `clear ◇ > ^ ( )`.
- **Seam, radius 138 — accidentals:** `♭` at 9 o'clock, `♯` at 3.

Two radii rather than the original's one. At radius 80, seven 38px targets get
36px of arc each and overlap; the crowding reads as an option-count problem and
is not one. At 100 each quality gets 45px of arc. A test asserts no two targets
anywhere on the ring can overlap — run it before changing any of these numbers.

Accidentals **toggle on entry**, not on release, so a single slide can go out to
♭, back through the hub and up to `maj7`. This is what makes `♭3maj7` reachable
in one gesture.

**Selection is by nearest item, not by angle sector.** Angle maths misbehaves
where the arcs meet on the horizontal.

Centre is clamped to `kEdgeX` / `kEdgeY` so nothing renders off-screen. Note the
consequence: a press near an edge does not open where the finger is.

`HapticFeedback.selectionClick()` on every selection change,
`lightImpact()` on open.

The ring only exists while a pointer is down, which makes it near-impossible to
inspect in a running app. It is pinned by golden images in `test/goldens/`;
regenerate with `flutter test --update-goldens` and *look at them*.

### 1.4 Editing charted chords

| Gesture | Result |
|---|---|
| Tap | Aim the pad at this chord |
| Tap the aimed chord again | Cycle beat count 0 → 1 → … → beats-per-bar → 0 |
| Swipe left / right | Nudge degree ∓1, wrapping 7→1 |
| Long-press | Open the ring, pre-highlighted on the current quality or mark |

Quality and mark are independent — committing one does not clear the other.

**Aim, then write.** Tapping a charted chord aims the pad at it: the next pad
tap, swipe or ring commit replaces that chord instead of appending to the end,
then aim clears and entry goes back to normal. Same for the keyboard. Everything
routes through `ChartController.write`, so no entry path needs to know about
selection.

The replacement keeps the chord's **id** — it is an edit, not a delete and an
insert, so widget keys stay stable — and its **beat dots**, which describe how
much of the bar the slot occupies and are a property of the bar's rhythm rather
than of whichever chord sits in it. Everything else comes from the pad.

This is a mode, and the design premise says modes must be visible and cheap to
leave. It is: a banner above the pad names the chord being replaced and carries
a cancel, the chord itself is outlined in the accent colour, and `Bar`,
`Section`, `Undo`, `Esc`, tapping the open bar, or switching charts all drop the
aim. A stale aim — the chord was undone away — falls back to appending rather
than silently doing nothing.

Aim clears after one replacement rather than advancing to the next chord.
Advancing would be faster for fixing a run of chords and more surprising for
fixing one; one is the common case.

The degree nudge is the answer to the original handoff's known gap. Horizontal
is the only free axis: vertical belongs to the scroll view, and a chart longer
than a screen has to scroll from anywhere, including from on top of a chord. A
nudge keeps a deliberately chosen quality (`1maj7` → `2maj7`) but carries the new
diatonic default when the old quality *was* the old degree's default (`1` → `2m`).

### 1.5 Bars and splits

Chords accumulate into the current bar — rendered with an accent border — until
the user closes it. No auto-close at four chords.

A bar of *n* chords splits evenly. Beat dots override the split and are laid out
as flex weights, which is also why variable-width numerals do not make bars
jitter: a numeral changing width moves nothing but itself.

Beat dots cap at the time signature, and a bar whose explicit dots do not sum to
the measure gets a warning tint — never a dialog. Entry stays permissive.

### 1.6 Sections

Stacked vertically, each with a name label. Tap cycles Intro · Verse · Chorus ·
Tag · Bridge · Outro · Turnaround · Solo. Long-press renames freely. New
sections get a cheap positional guess, which alternates Verse and Chorus.

**Repeated names are numbered automatically** — Intro · Verse 1 · Chorus 1 ·
Verse 2 · Chorus 2. The ordinal is *derived from position* by `sectionLabel`,
not stored in `ChartSection.name`, so it stays honest: delete the first of three
verses and the other two become 1 and 2 with nothing to renumber and no gap
left behind. Free-text names get it for free — two sections called "Guitar solo"
become "Guitar solo 1" and "Guitar solo 2".

A name used once is not numbered; the ordinal appears on both the moment a
second section takes the same name. Renaming edits the base name, never the
displayed number.

If someone later wants repeated choruses left unnumbered — the argument being
that verses differ and choruses do not — that is a rule in `sectionLabel` and
nothing else has to change.

### 1.7 Chrome

`Bar` · `Section` · `Undo`, at 5:3:2 widths — `Bar` is the most-pressed control
in the app.

Undo is a snapshot stack, not a chord stack: every model class is immutable, so
a snapshot is one pointer copy. Radial edits, beat changes and renames are
undoable too. Capped at 200. Cleared when switching charts. No redo.

### 1.8 The library

The app's home. Charts are pushed on top of it, which is what gives the back
gesture and the back arrow somewhere to land. On launch the last chart is
reopened immediately with the library already underneath.

Rows carry title, artist, bar count, relative time, key and time signature. The
overflow menu duplicates or deletes. A search field filters on every
whitespace-separated term across title, artist, key and time signature, so
"wagon crow" finds a song by half its title and half its artist.

Search deliberately does not match section names or chord content: that would
mean loading every chart, which is free locally and emphatically not free
against a document store. If it turns out to matter, it wants a denormalised
search field on the document, not a client-side scan.

### 1.9 Web and keyboard

| Input | Result |
|---|---|
| `1`–`7` | Insert degree with default quality |
| `0` or `%` | Insert repeat token |
| `Enter` | Close bar |
| `Shift+Enter` | New section |
| Hold `1`–`7` | Open the ring; arrows or mouse to select; release to commit |
| `↑` / `↓` after a number | 7th / major-minor flip |
| `←` / `→` after a number | Nudge degree |
| `-` / `=` | Flat / sharp |
| `Backspace` | Undo |
| `Esc` | Cancel the ring |

Typing a digit inserts immediately and a held key reopens the ring **on the
chord just written**. Waiting for key-up to disambiguate hold-from-tap would put
latency on the most common keystroke in the app.

Handling is app-global via `HardwareKeyboard.addHandler` rather than a focused
node — a stray tap must never quietly disarm chord entry. It stands down when a
route sits on top of the chart, or when a text field has focus.

**Unverified.** The browser automation available here dispatches Enter and arrow
keys with an empty `key` field, which Flutter cannot map, so only the digit
bindings have been exercised end to end in a real browser. The mapping is
straightforward but this is the first thing to try by hand.

---

## 2. Data model

```dart
enum ChordMark { none, diamond, push, marcato, optional }

class ChartChord {
  final String id;
  final int? degree;        // 1-7, null when isRepeat
  final bool isRepeat;      // the % token
  final String accidental;  // '', 'b', '#'
  final String quality;     // '', 'm', 'dim', '7', 'm7', 'maj7', '6', '9', 'sus4', 'aug'
  final int beats;          // 0 = use implicit even split
  final ChordMark mark;
}

class ChartBar    { final String id; final List<ChartChord> chords; }
class ChartSection{ final String id; final String name; final List<ChartBar> bars; }

class Chart {
  final String id;          // also the document id
  final String title;
  final String? artist;
  final int? keySemitone;   // 0 = C … 11 = B, null = never set
  final String timeSignature;
  final String? ownerId;    // for auth-scoped queries and rules
  final int schemaVersion;
  final List<ChartSection> sections;
  final DateTime updatedAt;
}
```

- `quality` is a plain string so the ring's option set can be reordered or
  extended without a migration.
- `isRepeat` is a token, not a resolved copy. `%` means the **previous chord**,
  decided and consistent. It stays unresolved in storage so editing an earlier
  chord propagates; `resolveBar` resolves at render and export time only. A `%`
  alone in a bar is drawn as a full-measure repeat, which is what it means in
  practice when a whole bar holds.
- Everything carries an `id`. Duplicating a chart re-ids every section, bar and
  chord — two charts must never share ids.
- `ownerId` and `schemaVersion` are written now, while there is nothing to
  back-fill.

Models are hand-written rather than `freezed`: seven small classes, and the
`copyWith`/`toJson` cost less than the codegen step. Watch the one trap —
`copyWith` null-coalesces, so clearing a nullable field needs an explicit flag
(`clearKey`, `clearBarsPerRow`). There are tests for both.

---

## 3. Architecture

```
lib/
  data/
    chart_repository.dart       storage interface + ChartSummary
    local_chart_repository.dart SharedPreferences implementation, migration
  model/chart.dart              data model, JSON, default qualities
  state/
    chart_controller.dart       chart tree, undo, % resolution, library ops
    settings.dart               face, theme, bars-per-row, thresholds
  theme/app_theme.dart          palettes (Paper / Stage), the thirteen faces
  widgets/
    library_page.dart           home: every chart, search
    chart_screen.dart           the editor, pushed over the library
    gesture_shell.dart          raw-pointer tap / swipe / hold, shared
    radial.dart                 ring geometry, selection, commit
    pad.dart                    eight cells + chrome row
    chart_view.dart             sections, bars, chord slots
    chord_glyph.dart            one chord: numeral, dots, marks
    top_bar.dart                title, key, time signature, settings
    settings_page.dart          appearance, bars per row, hand, feel
    paper.dart                  background grain, sketch underline
```

State is Riverpod. `ChartController` holds the open chart; the library is a
`StreamProvider` over the repository.

**The look** (`ChartLook`) is injected in `MaterialApp.builder`, above the
`Navigator`, so dialogs, sheets and pushed routes read the same palette and
face. Putting it under `home` does not work and fails confusingly.

**A recurring trap, hit twice:** reading `ref` inside `dispose` throws. Resolve
notifiers in `initState` and hold them — and assign them eagerly, because a
`late final` initialiser will first run inside `dispose`, which is the exact
thing being avoided.

### 3.1 Storage and the Firestore seam

`ChartRepository` is the only thing that touches storage.
`LocalChartRepository` implements it over `SharedPreferences`, one entry per
chart, keyed like a document collection. The whole library is held in memory —
hundreds of songs at a few KB each — so the listing is always derived from the
documents and there is no separate index to drift out of sync.

A `FirestoreChartRepository` implements the same interface and nothing above it
changes. The interface is already async and stream-shaped for that reason:

- `watchCharts()` → `collection.snapshots()`. The library rebuilds from a stream
  today, so live cross-device updates need no UI change.
- `load` / `save` / `delete` → `doc(id).get()/set()/delete()`.
- Writes are debounced (`saveDebounceProvider`, 600 ms) and skipped entirely
  when nothing changed. One write per pause instead of one per chord.
- The document shape is Firestore-legal: Firestore forbids an array directly
  inside an array, and this nests array → map → array → map → array → map.
- `main()` resolves the boot chart before the first frame. A networked
  repository should do that behind a splash instead; it is the only part of the
  startup sequence that has to change.

The pre-library single chart is imported on first launch and its key consumed,
so it cannot be imported twice.

### 3.2 Look

Two palettes, Paper and Stage, plus System. Stage exists because charts get read
in dark rooms. Thirteen hand-lettered faces via `google_fonts`, default **Just
Another Hand** — condensed enough for four chords in a phone-width bar. Each
carries a per-face optical scale; these faces disagree wildly about what a given
point size looks like. A test asserts every family still resolves in the
manifest. Bundle the `.ttf`s into `assets/` before shipping if first launch has
to work offline.

---

## 4. Still open

Ranked by how much they will hurt.

1. **Threshold tuning on real hardware.** See §1.2. Nothing else on this list
   affects whether the app is usable at speed.
2. **Export.** Step 9 of the original build order, not started. `pdf` +
   `printing` for print and AirDrop, `share_plus` for files. The renderer would
   need a paged, non-interactive variant.
3. **Firestore.** Interface ready; auth, security rules, conflict resolution
   beyond last-write-wins on `updatedAt`, and delete tombstones all need
   decisions rather than code.
4. **Bar advance.** Whether beats filling a measure should auto-advance. Not
   implemented because it would fire on every bar entered with dots, which is
   most of them once anyone starts using dots. Swipe-right on the pad is not
   available — that gesture means ♯ on a number cell.
5. **Redo.** The undo stack is linear and one-directional.
6. **Minor keys.** The key is a pitch, with no major/minor flag. If it turns out
   to matter it wants that flag, not an enharmonic spelling switch.
7. **Section reordering and deletion from the UI.** `deleteSection` exists on
   the controller with no gesture attached.
8. **Search depth.** See §1.8 — needs a denormalised field, not a scan.

## 5. Verification

`flutter test` — 99 tests. Model and controller logic, ring geometry and commit
behaviour, repository CRUD and migration, search filtering, and widget tests
that drive the real tree end to end (pad gesture → ring → chart, scrolling over
a chord, library navigation, settings).

Three golden images pin the ring's layout. Text renders as boxes in them because
no font loads in the test environment; the geometry is the point.

Known-unverified: the keyboard layer beyond digits (§1.9), and anything about
how the gestures actually feel.
