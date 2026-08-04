# NNS Chart

Fast-entry Nashville Number System chart editor. Flutter — touch first, with a
keyboard-equivalent layer for web and desktop.

```bash
flutter run
```

```bash
flutter test
```

Build order from the handoff is complete through step 8 (responsive layout).
Export (step 9) is not built.

---

## Decisions taken on the open questions

The handoff left seven questions open. All seven are answered in code; the
reasoning is here so it can be argued with.

**1 · Changing the degree of an existing chord.** Ranked the most likely source
of frustration, and it was. **Swipe a charted chord left or right** to nudge its
degree ±1, wrapping 7→1. Horizontal was the only free axis: vertical belongs to
the scroll view, and a chart longer than a screen has to scroll from anywhere,
including from on top of a chord. Nudging keeps a deliberately chosen quality
(`1maj7` → `2maj7`) but carries the new diatonic default when the old quality
*was* the old degree's default (`1` → `2m`).

**2 · Time signature.** Added to the model and used, not reserved. It drives the
beat-dot cap (3 in 3/4, 6 in 6/8 — the hardcoded 4 was wrong) and the
"doesn't add up" tint. Tap the signature chip in the top bar to cycle
4/4 · 3/4 · 6/8 · 2/4 · 12/8 · 5/4.

**3 · `%` semantics.** **Previous chord**, uniformly. Previous-*measure* falls
apart the moment a bar holds two chords, and per-chord degrades gracefully: a
`%` alone in a bar reads as a whole-measure repeat anyway, and is drawn larger
when it is. Tokens stay unresolved in storage — editing an earlier chord
propagates through every `%` pointing at it. Resolution happens in `resolveBar`,
at render time only.

**4 · Ring option count.** Kept all seven qualities, but **split the ring into
two radii**: marks stay at 80, qualities move out to 100. At the prototype's
single radius of 80, seven 38px targets get 36px of arc each — they physically
overlap. That is visible in `test/goldens/` and is why the crowding felt like a
count problem. At radius 100 each quality gets 45px of arc with 34px targets,
which is comfortable without cutting the option set. `7` sits at 12 o'clock.
A test asserts no two targets on the ring can overlap.

**5 · Accidentals combining with ring qualities.** ♭ and ♯ are **sticky toggles
on the ring**, at 9 and 3 o'clock — the horizontal seam the two arcs
deliberately leave empty — pushed out to radius 138 so nearest-item selection
can still tell them from the end of each arc. They toggle on *entry*, not on
release, so one continuous slide does ♭ → maj7 → up. `♭3maj7` is now a single
gesture. The hub live-previews the chord being built.

**6 · Bar advance.** Not resolved by a pad swipe. Swipe-right on a number cell
already means ♯, and the pad background is too thin a target to be reliable.
Instead `Bar` gets the widest button on the chrome row (5:3:2 against Section
and Undo) plus `Enter`. Auto-advance on a full measure is not implemented —
it would fire on every bar entered with dots, which is most of them once
someone starts using dots.

**7 · Section naming.** Unchanged from the handoff: tap cycles the eight names,
long-press opens free-text rename. Cheap guess, cheap correction.

## Deviations from the handoff

- **No `freezed`/`json_serializable`.** The model is seven small classes; the
  hand-written `copyWith` and `toJson` cost less than the codegen step.
- **`shared_preferences`, not `drift` or `hive_ce`.** One chart, serialized as a
  JSON blob. When a chart *library* lands, this is the thing to replace — the
  swap is confined to `ChartController._persist` and `build`.
- **Undo is a snapshot stack, not a chord stack.** Every model class is
  immutable, so a snapshot is one pointer copy. It costs nothing, and it means
  radial edits, beat changes, and renames are undoable too — not just entry.
  Capped at 200.
- **Keyboard handling is app-global**, via `HardwareKeyboard.addHandler` rather
  than a focused `Focus` node. There is one screen, and a stray tap must never
  quietly disarm chord entry. It steps aside for a live text field.
- **Typing a digit inserts immediately**, then a held key reopens the radial on
  the chord just written. Waiting for key-up to disambiguate hold-vs-tap would
  put latency on the most common keystroke in the app.
- **The look is injected above the `Navigator`** (`MaterialApp.builder`) so
  dialogs and sheets, which build in the overlay rather than under `home`, read
  the same palette and face.

## Two things worth knowing

**The radial's rendering is verified by golden tests, not by eye.** It only
exists while a pointer is down, which makes it awkward to inspect in a running
app. `test/goldens/` pins three states — pre-highlighted, sliding onto a mark,
and flat-armed. Regenerate with `flutter test --update-goldens`. Text renders as
boxes in goldens because no font is loaded in the test environment; the geometry
is the point.

**Everything from §1.2 is still a guess about real hardware.** The hold
threshold (360 ms) and swipe threshold (18 px) are live sliders on the settings
page, so they can be tuned on a phone while a song is playing rather than
recompiled.

## The top bar

`Title / artist` (tap to edit) · `KEY` · time signature · settings.

The **key** lives here rather than in settings, because it belongs to the song
and it is the first thing anyone asks at a rehearsal. The chip shows it in the
chart hand, in the accent colour, so it reads from a stand at distance; unset
shows a dash rather than defaulting to C, because a wrong key is worse than an
obviously missing one. Tap it for all twelve at once — cycling a chromatic
scale to reach A♭ is not "quick". The sheet clears the key too.

Black keys are spelled the way charts actually write them: C♯ D♯→E♭ F♯ G♯→A♭
A♯→B♭. No enharmonic toggle; if that turns out to matter, it wants a
major/minor flag alongside it rather than a spelling switch on its own.

## Settings

One page, behind the slider button in the top bar. Back out with the arrow at
the top left, or the platform back gesture. While any route sits on top of the
chart — settings, a dialog, a sheet — chart key entry stands down, so typing on
those routes can't write chords into the chart behind them.

**Appearance** — System, Paper, or Stage. System follows the platform and
repaints live when it flips; Paper and Stage pin it. Stage is the dark one, and
it is the reason dark mode exists here at all: charts get read in dark rooms.

**Bars per row** — Responsive by default, deriving the column count from
available width (2 up on phone portrait, 4 on tablet or landscape, up to 8 on
wide web). Pick a number to override it. Worth doing in both directions: 1 or 2
gives chords big enough to read off a stand from a few feet back, and forcing 4
on a phone gets a whole verse on screen at once.

**Chart hand** — see below.

**Feel** — hold and swipe thresholds, haptics.

**Chart** — clear, behind a confirm.

## Type

The chart is hand-lettered; the chrome is not. Thirteen faces ship — each row in
the picker renders a real bar of chart (`1  ♭7  4sus4  5`) in its own face,
because the only thing that matters is how `♭7` looks at size.

| Face | Character |
|---|---|
| **Just Another Hand** (default) | Condensed marker. Narrow enough for four chords in a tight bar. |
| **Caveat Brush** | Round brush marker. Warm, with the most legible digits of the set. |
| **Permanent Marker** | Fat Sharpie. Loudest; digits get chunky when four chords share a bar. |
| **Kalam** | Brush pen with real weights. Calm and very readable. |
| **Sriracha** | Clean brush marker, slight forward lean. |
| **Gochi Hand** | Blunt felt-tip. Rounder and friendlier than Permanent Marker. |
| **Rock Salt** | Scrawled marker. Most "napkin", least legible. |
| **Shadows Into Light** | Light marker pen. Airy — best on Paper. |
| **Nanum Pen Script** | Thin pen script. Fast and loose, still legible. |
| **Marck Script** | Flowing brush script. The most calligraphic option here. |
| **Architects Daughter** | Draftsman felt-tip. Even and tidy. |
| **Amatic SC** | Very condensed hand. Good for long section names. |
| **Patrick Hand** | Neat ballpoint hand. The quiet choice. |

Faces carry a per-face optical scale, because these disagree wildly about what a
given point size looks like — Just Another Hand needs 1.55× to sit at the same
apparent size as Caveat Brush at 1.0×. A test asserts every family here still
resolves in the `google_fonts` manifest.

None of these ship tabular figures, so digit widths differ between glyphs. That
would normally make bars jitter as a chord changes — here it doesn't, because
chords are laid out in flex slots sized by beat count, so a numeral changing
width moves nothing but itself.

Faces are pulled at runtime by `google_fonts` and cached. Bundle the `.ttf`s
into `assets/` before shipping if first launch has to work offline.

## Layout

```
lib/
  model/chart.dart              data model, JSON, default qualities
  state/chart_controller.dart   the chart tree, undo, % resolution
  state/settings.dart           face, theme, thresholds — all persisted
  theme/app_theme.dart          palettes (Paper / Stage) and the face list
  widgets/
    gesture_shell.dart          raw-pointer tap / swipe / hold, shared
    radial.dart                 the ring: geometry, selection, commit
    pad.dart                    eight cells + chrome row
    chart_view.dart             sections, bars, chord slots
    chord_glyph.dart            one chord: numeral, dots, marks
    paper.dart                  background grain, sketch underline
    top_bar.dart                title, time signature, settings entry
    settings_page.dart          appearance, bars per row, hand, feel
```
