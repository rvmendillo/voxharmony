---
title: "VoxHarmony Studio architecture spine"
template: arch-spine
status: final
created: 2026-12-23
updated: 2026-12-23
sources:
  - ../prd-voxharmony/prd-voxharmony.md
  - "github.com/rvmendillo/maichart, MaiCore (branch claude/happy-goodall-mhg8ol, commit 5c3fe04)"
  - "github.com/rvmendillo/portfolio, ios/VoiceHarmony"
---

# VoxHarmony Studio architecture spine

## Table of Contents

- [Context and inherited invariants](#context-and-inherited-invariants)
- [Coupling radar](#coupling-radar)
- [Design paradigm and boundaries](#design-paradigm-and-boundaries)
- [AI and probabilistic boundaries](#ai-and-probabilistic-boundaries)
- [Invariants and decisions](#invariants-and-decisions)
- [Consistency conventions](#consistency-conventions)
- [Stack](#stack)
- [Structural seed and operations](#structural-seed-and-operations)
- [Capability map](#capability-map)
- [Explicitly deferred decisions](#explicitly-deferred-decisions)

## Context and inherited invariants

The [PRD](../prd-voxharmony/prd-voxharmony.md) sets nine invariants. The ones that shape the code are own voice (INV-1), on the device (INV-2), one choice per note (INV-4), heard is exported (INV-5) and the singer decides (INV-6). Its tightest numbers are vowel colour within 10 % passable and 8 % good (OKR-1), delay within 2 ms and 1 ms (OKR-2) and pitch within 10 and 5 cents (OKR-3).

The [constitution](../../../.specify/memory/constitution.md) adds two rules for the code: logic lives in a package without Apple-only code, and tests make their own voices.

## Coupling radar

- Key, tempo and chords are used by the note view, the planner and the jazz lines. One `Take` document holds the value in use, whether estimated or chosen (AD-5, AD-7).
- Every epic draws or renders against time. There is one clock (AD-2).
- Four epics change what is heard. All of them end in the same planner output and the same renderer (AD-4, AD-6).

## Design paradigm and boundaries

A pure core with a thin app around it. `VoxCore` is a set of functions from values to values: samples in, analysis, arrangement and samples out. The app owns time, files, the microphone, the speaker and the screen.

```mermaid
flowchart LR
  Mic[Microphone or file] --> App
  subgraph App[App target: SwiftUI, AVFoundation, Core ML]
    Library[Take library] --> Studio[Studio model]
    Studio --> Player[Player]
  end
  Studio -->|samples, note events| Core
  subgraph Core[VoxCore: Foundation only]
    Listen --> Chords --> Harmony --> Voice
    Music[Music theory] --> Listen & Chords & Harmony
    DSP --> Listen & Voice
  end
  Voice -->|stems, mixed blocks| Player
```

Arrows point the way data moves. `VoxCore` never imports the app or an Apple framework.

## AI and probabilistic boundaries

Basic Pitch is the only learned model. It proposes note events with onsets. It never decides alone:

- Pitch and notes come from VoxCore's own tracker. Basic Pitch tells when several voices sound at once. Its onsets were tried on 40 real singers and made the notes worse, so they are not used.
- If the model fails to load or run, the analysis continues without it (E02-REQ-08).
- Key, tempo and chords are estimates with a confidence and alternatives, and the singer's choice always wins (AD-7).
- Quality gates are the OKR-4, OKR-5 and OKR-6 tests. They run on every push and need no model, because CI on Linux has none.

## Invariants and decisions

### AD-1 — A core without Apple frameworks

- **Binds:** all
- **Prevents:** musical logic that can only be checked on a Mac.
- **Rule:** `VoxCore` imports only Foundation. Anything that needs AVFoundation, Core ML or UIKit sits in the app and passes plain values.
- **Why:** the builder has no Mac; the core must be testable on Linux.

### AD-2 — One clock

- **Binds:** all
- **Prevents:** voices, notes and chords that drift apart.
- **Rule:** time is seconds from the first sample of the take. Every stem has the take's sample rate and length. A sample index is `round(time * sampleRate)`.

### AD-3 — One pitch space

- **Binds:** E02, E03, E04, E05
- **Prevents:** harmonies tuned to a piano while the singer is not.
- **Rule:** pitch is a MIDI number, with fractions, where 69 is 440 Hz. A sung note is a whole number after the take's tuning is removed. A harmony sounds at the lead's own pitch moved by the planned interval, so the singer's tuning and vibrato carry over.

### AD-4 — One planner output

- **Binds:** E03, E04, E05
- **Prevents:** each style bringing its own renderer.
- **Rule:** every style, jazz lines included, produces the same thing: for each voice, a list of planned notes with start, end, lead pitch and target pitch. The renderer knows nothing about keys, chords or styles.

### AD-5 — The take document is the truth

- **Binds:** all
- **Prevents:** choices lost on restart, and stale renders shown as current.
- **Rule:** `Take` is a versioned Codable document with the singer's choices and the analysis. Stems are a cache keyed by what they were made from; the app keeps the ones that sound and, for takes under three minutes, the ones before. Sound is read at 44.1 or 48 kHz, whatever the file has, and stays in the file as it was. Rendering is a pure function of the recording and the document.

### AD-6 — One mixer

- **Binds:** E03, E05
- **Prevents:** an export that differs from the preview.
- **Rule:** the audio callback and the exporter call the same `Mixer`. Inside the callback nothing can wait: no allocation, no lock that blocks, no file and no Objective-C call. New settings are picked up with a lock attempt that gives up at once.
- **Why:** INV-5.

### AD-7 — Chosen beats estimated

- **Binds:** E02, E04
- **Prevents:** a new analysis wiping the singer's correction.
- **Rule:** each estimated value is stored next to an optional chosen value. Code reads the chosen one first. Re-analysis writes only estimates.

### AD-8 — Randomness has a seed

- **Binds:** E03, E05
- **Prevents:** a different sound each time the same take is opened.
- **Rule:** humanising and improvisation draw only from `SeededRandom`, with a seed kept in the take. Re-roll stores a new seed.

### AD-9 — Voices are shifted pitch by pitch period

- **Binds:** E03, E05
- **Prevents:** vowel colour that moves with pitch (OKR-1) and delay (OKR-2).
- **Rule:** a voice is made period by period. Every period is split into the pulse of the vocal folds and the ringing of the mouth (linear prediction). The pulses are laid down at the planned spacing and ring again as before. Sounds without a clear pitch are copied, not shifted.
- **Why:** plain TD-PSOLA lost resonances that lie between two overtones. On the same vowels the error of the overtone levels fell from 2.2 to 1.0 dB at the median and from 9.7 to 4.2 dB at worst. Pitch stays within 1 cent, formants within 2.5 % in 9 of 10 cases.

### AD-10 — The 0.3.0 folder is a guest

- **Binds:** E01, E06
- **Prevents:** losing recordings when 1.0 replaces 0.3.0.
- **Rule:** new takes live in `Documents/VoxHarmony/Takes/<id>/`. Files that 0.3.0 left in `Documents/VoxHarmony/` are listed as takes where they are, never moved, and deleted only when the singer deletes that take.

### AD-11 — No third-party packages

- **Binds:** all
- **Prevents:** licence and supply surprises in an app that handles private singing.
- **Rule:** the app links Apple frameworks and `VoxCore` only. The Basic Pitch model is vendored with its licence. `VoxDemo`, the test voice, is used only in debug and simulator builds; the IPA check fails when it is found in a build for devices.

### AD-12 — Effects sit in the mixer

- **Binds:** E07
- **Prevents:** effects that are heard but not exported, or that need a new render for every slider move.
- **Rule:** the lead goes through its effect and then through its level and pan, so that its level never changes how hard the effect works. The harmonies go through level and pan first, because they share one effect. Then comes the sum, then the limiter. An effect owns its memory from the start and fades in and out when it changes. An effect that is off is skipped, not run at zero. Levels inside an effect are measured from the loudness of the take, so quiet and loud recordings sound alike.

### AD-13 — Tune is a pitch plan

- **Binds:** E07
- **Prevents:** a second pitch engine, and harmonies that clash with a tuned lead.
- **Rule:** Tune turns the lead's own pitch trace into a corrected one. The lead is then sung by the same shifter as any harmony voice. Harmony targets are taken from the corrected line.
- **Why:** AD-4 and AD-9 already give a shifter that keeps vowels and timing.

### AD-14 — One score for every program

- **Binds:** E08
- **Prevents:** a MIDI file, a score and a project that disagree.
- **Rule:** one `Score` value holds tempo, metre, key, chords and every voice's notes and stem. The score on the screen, the PDF, and MIDI, MusicXML and DAWproject all come from it, through pure functions in `VoxCore`. The app only puts the files into the share sheet.

### AD-15 — A song is a take with more tracks

- **Binds:** E09, E10
- **Prevents:** two kinds of documents, and takes that have to be converted.
- **Rule:** `Take` gains a list of added tracks. The lead and its harmonies stay what they are. A take without added tracks looks and sounds as before.

### AD-16 — Every track becomes a stem

- **Binds:** E09, E10
- **Prevents:** a second engine for clips, drums and instruments.
- **Rule:** clips, patterns and parts are rendered by `VoxCore` into stems of the song's length, off the audio thread. The mixer only mixes stems. Changing one track renders only that track.

### AD-17 — Edits are values

- **Binds:** E09, E10
- **Prevents:** an undo that forgets something.
- **Rule:** an edit is a function from one take document to the next. Undo and redo keep whole documents, which share their unchanged parts. Recordings are never edited (INV-10).

### AD-18 — A picture belongs to a recording

- **Binds:** E11
- **Prevents:** pictures that drift away from their voices after an edit, and a second kind of project for videos.
- **Rule:** A film is a file in `clips/` without sound. A clip, or the take, holds its name and the second of the film at which the first sample was sung. Both times come from the one clock of the device. `FilmPlan` turns a take into pictures with places in time; the app only draws them. A karaoke take is a normal take with the song as a track. Songs live in `Songs/`, and a take gets its own copy.

## Consistency conventions

| Concern | Convention |
|---|---|
| Names | Types and files share a name. The PRD's nouns are used as written: `Take`, `SungNote`, `Key`, `Chord`, `Style`, `Voice`, `Stem` |
| Intervals | Whole semitones, positive upwards |
| Voices | Up to four per style, in the order shown, `voice-1` to `voice-4` |
| Pan and level | Pan −1 (left) to 1 (right), constant power. Levels are linear gains; the screen shows percent |
| Errors | `VoxCore` returns empty results or throws typed errors. The app turns them into the sentences in `EXPERIENCE.md#state-patterns` |
| Threads | Analysis and rendering run off the main actor and can be cancelled. The screen state is `@Observable` on the main actor |
| Dates and ids | ISO 8601, UUID |
| Text | English. Sentences for the singer sit in the app target. The take store only gives earlier and recovered takes a plain name |

## Stack

| Name | Version |
|---|---|
| Swift | tools 5.9, language mode 5; tested with 6.1.2 on Linux and the Xcode toolchain on macOS |
| Xcode | newest 26.x on the `macos-26-intel` image (26.6 on 2026-12-23) |
| iOS | 17.0 and later |
| XcodeGen | 2.49.1, fixed by checksum in `scripts/xcodegen.sh` |
| Basic Pitch | `nmp` Core ML model, Apache-2.0, as vendored in maichart |
| OpenSpec | 2.4.1 |

## Structural seed and operations

```
VoxCore/
  Package.swift
  Sources/VoxCore/
    Audio/     AudioSamples, WAVFile
    DSP/       FFT, Spectral
    Music/     Key, Scale, Chord, Solfege
    Listen/    PitchTracker, Tuning, NoteFinder, BasicPitch, KeyFinder, BeatFinder
    Chords/    MelodyChords, SongChords, SongAligner
    Harmony/   Style, HarmonyPlanner, JazzLine
    Voice/     PeriodMarks, VoiceShifter, Humanizer, Tuner, Mixer
    Effects/   filters, compressor, delay, reverb, presets
    Tracks/    Track, Clip, edits, clip rendering, metronome
    Sounds/    drums, instruments, patterns, backings
    Score/     Score, engraving, MIDIFile, MusicXML, DAWProject, ZIP
    Take/      Take, the document
  Sources/voxcli/        analyse and render a WAV from the command line
  Tests/VoxCoreTests/    includes SyntheticVoice
App/
  Sources/   App, Takes, Studio, Audio, Support
  Models/    NMPModel.mlpackage
  Resources/ Assets.xcassets, Licenses
  Tests/, UITests/
project.yml, scripts/, .github/workflows/ios.yml
```

There is no server and no metered cost. Delivery is an unsigned IPA from GitHub Actions: a Linux job tests `VoxCore` and the repository, then a macOS job builds, tests, takes screenshots and checks the IPA. A passing push updates one pre-release, `nightly`. The owner signs and installs it.

Before a release, `scripts/check.sh` and CI are green, the OKR tests are at least passable, and the owner has gone through the listening checklist.

## Capability map

| Epic | Lives in | Governed by |
|---|---|---|
| E01 Studio base | `Audio/`, `Take/`, `App/Takes`, `App/Audio` | AD-1, AD-2, AD-5, AD-10, AD-11 |
| E02 Listening | `Listen/`, `Music/`, `App/Studio` | AD-2, AD-3, AD-7 |
| E03 Your voice in harmony | `Harmony/`, `Voice/`, `App/Audio` | AD-3, AD-4, AD-6, AD-8, AD-9 |
| E04 Chords | `Chords/`, `App/Studio` | AD-2, AD-7 |
| E05 Styles | `Harmony/` | AD-4, AD-8 |
| E07 Effects | `Voice/`, `Effects/`, `App/Studio` | AD-4, AD-6, AD-9, AD-12, AD-13 |
| E09 Multitrack | `Tracks/`, `App/Studio` | AD-2, AD-5, AD-6, AD-15, AD-16, AD-17 |
| E10 Beats and instruments | `Sounds/`, `App/Studio` | AD-11, AD-15, AD-16, AD-17 |
| E11 Karaoke and video | `Karaoke/`, `Video/`, `App/Karaoke`, `App/Film` | AD-10, AD-16, AD-18 |
| E08 Score and exchange | `Score/`, `App/Studio` | AD-2, AD-11, AD-14 |
| E06 Release 1.0 | `App/`, `docs/` | AD-10, AD-11 |

## Explicitly deferred decisions

| Decision | Owner | Revisit when |
|---|---|---|
| How notes, keys and chords are scored | E02, E04 | their tests miss a passable band |
| How much each voice is humanised | E03 | the owner has listened (OQ-1) |
| Signing and TestFlight | the owner | the owner wants installs without a sideloading tool |
