---
title: "VoxHarmony Studio 1.0"
template: prd
status: final
created: 2026-12-23
updated: 2026-12-23
sources:
  - "the shared ChatGPT conversation 'Create Harmony IPA App'"
  - "github.com/rvmendillo/portfolio, ios/VoiceHarmony (version 0.3.0)"
  - "four private sample harmonies, measured and not stored here"
---

# VoxHarmony Studio 1.0

## Table of Contents

- [Problem and users](#problem-and-users)
- [OKRs](#okrs)
- [Scope and non-goals](#scope-and-non-goals)
- [Invariants](#invariants)
- [Shared nouns and seams](#shared-nouns-and-seams)
- [Journeys](#journeys)
- [Capabilities Matrix](#capabilities-matrix)
- [Epic map](#epic-map)
- [Deferred decisions and risks](#deferred-decisions-and-risks)

## Problem and users

This document is for whoever builds or reviews the app. It builds on version 0.3.0 and on the owner's requests in the shared conversation. Stakes: personal use, in a public repository.

A singer has a melody and wants to hear it with harmonies, in their own voice, without a studio, other singers or music theory. Version 0.3.0 tried this. It moved the vowel colour together with the pitch, so the harmonies stopped sounding like the singer. Its harmonies trailed the lead, changed in steps and ignored singing that sat between two piano keys. Its key and chords were rough guesses that nobody could correct.

VoxHarmony Studio records or imports one sung melody and returns it with harmony voices made from that same recording. It works out the key, the notes and likely chords, and offers pop, solfège, pentatonic and jazz styles. It can tune the lead and give the voices effects. Around the voice grows a song: more tracks, a beat, instruments and a backing from the chords, on a timeline like that of a digital audio workstation. The result leaves as a finished mix, as a score, or as files that other music programs open. Everything runs on the iPhone or iPad.

It serves singers who arrange by ear: people who know solfège, sing in groups or record covers. It can also sing karaoke and film itself, part by part, for one video. It is not for plug-ins of other makers or for cutting films.

## OKRs

**Objective 1: the harmonies sound like the same singer.**

| ID | Measure | 0.3.0 | Passable | Good | Excellent | How it is measured | Epics |
|---|---|---|---|---|---|---|---|
| OKR-1 | **Vowel colour kept:** largest move of the first two formants, −12 to +12 semitones | 15 to 54 % (same method) | 10 % | 8 % | 4 % | Core test on synthetic vowels against the same voice singing the target pitch, where a meter finds the true formants; repeated with Praat | E03 |
| OKR-2 | **In time:** delay behind the lead with humanising off | not compensated | 2 ms | 1 ms | 0.2 ms | Core test by cross-correlation | E03 |
| OKR-3 | **In tune:** distance from the planned pitch | one step per 46 ms | 10 cents | 5 cents | 2 cents | Core test with a separate pitch reader | E03 |

**Objective 2: the music is right, and the singer decides.**

| ID | Measure | 0.3.0 | Passable | Good | Excellent | How it is measured | Epics |
|---|---|---|---|---|---|---|---|
| OKR-4 | **Melody read right:** share of voiced frames within 20 cents | whole semitones only | 95 % | 98 % | 99.5 % | Core test on synthetic singing in five voice ranges, on average; repeated on 40 real singers when the tracker changes | E02 |
| OKR-5 | **Key read right:** first choice on folk songs moved through 12 keys | not measured | 90 % | 95 % | 100 % | Core test on public-domain melodies | E02 |
| OKR-6 | **Useful chords:** share of beats where the songbook chord is in one of the three proposals | not measured | 60 % | 75 % | 85 % | Core test on public-domain songs | E04 |

**Objective 3: hearing the first harmony is quick.**

| ID | Measure | 0.3.0 | Passable | Good | Excellent | How it is measured | Epics |
|---|---|---|---|---|---|---|---|
| OKR-7 | **Short wait:** from the end of a 60-second take to the first harmony | not measured | 20 s | 10 s | 5 s | Timed simulator test, then the listening checklist on the owner's phone | E02, E03 |

Counter-metrics: no sample above −1 dBFS keeps OKR-1 to OKR-3 honest. An IPA of 15 MB or less keeps OKR-4 honest, because a large model would be an easy way to buy accuracy.

## Scope and non-goals

**In now**

- Record, import, name, play and delete takes. Recordings from 0.3.0 appear too.
- Pitch, tuning, notes with solfège names, key with three candidates, tempo.
- Harmony styles: Pop + Pentatonic, Pop Solfège, Pentatonic Stack, Wide Halo, Jazz Color, Pop + Jazz, and four learned from the owner's samples: Acapella Triad, Choir Stack, Open Tides, Pentatonic Parallel.
- Chords from the melody alone, and from any recording that has chords in it: an imported song, or a take sung with a guitar or a piano.
- Improvised jazz lines that stay in key and can be re-rolled.
- Per-voice level, pan, mute and solo. Export to M4A, WAV and stems.
- Tune: the lead moves to the key, from a gentle touch to the hard-tuned sound. The harmonies follow.
- Vocal effects for the lead and the harmonies, as presets with an amount and a room size, and deeper or brighter voice types.
- Multitrack, as in BandLab, Pro Tools and Cubase: voices and sounds on a timeline, clips to move, trim, split and fade, undo, loop, recording over the music with count-in and metronome, a mixer with effects on every track.
- Beats and instruments, as in FL Studio: a step sequencer, a piano roll, drums and instruments that the app makes itself, and a backing that follows the chords.
- Score, as in Sibelius: lead and harmonies as staves with chord symbols and solfège, and PDF, MusicXML, MIDI, lined-up stems and a DAWproject file for BandLab, FL Studio, Sibelius, Pro Tools and Cubase.
- Karaoke: any song from the device, the singer turned down, lyrics with times, a pitch guide with points, and the own voice in wired headphones. The result is a take.
- Video: the camera beside every recorder, and one film of all parts with the mix and the lyrics.
- iPhone and iPad, portrait and landscape, VoiceOver and Dynamic Type.

**Later, if asked for**

- Learning a style inside the app from any imported harmony file.
- Moving single notes of the lead by hand. Harmony notes can be moved in the piano roll.
- Automation curves for levels and effects.
- VoxHarmony as a plug-in inside other programs.

**Never**

- Uploading singing, accounts, analytics or cloud processing.
- Hosting plug-ins of other makers, sample packs, a video editor, and working together online.
- Synthetic singers or anyone else's voice. Bark, a text-to-audio generator, was asked for as help with chords. It cannot read notes or chords, so Basic Pitch does that job.
- Songs or recordings bundled with the app or stored in the repository.

## Invariants

- **INV-1 — Own voice:** The app shall build every harmony voice from the singer's own take.
- **INV-2 — On the device:** The app shall make no network request.
- **INV-3 — Nothing lost:** IF the singer has not confirmed a delete, THEN the app shall keep every recording.
- **INV-4 — One choice per note:** The harmony planner shall choose each harmony pitch once per sung note.
- **INV-5 — Heard is exported:** The exporter shall mix with the same code as the preview.
- **INV-6 — The singer decides:** The app shall let the singer replace every estimated key, tempo and chord.
- **INV-7 — Signature rule:** The harmony planner shall answer mi–re–do with sol–fa–mi above and do–la–sol below in every major key.
- **INV-8 — No clipping:** The mixer shall keep every output sample at or below −1 dBFS.
- **INV-9 — No audio in the repository:** IF an audio file is tracked in the repository, THEN the repository check shall fail.
- **INV-10 — Original kept:** The app shall leave every recording file as it was sung.

## Shared nouns and seams

| Noun | What it is | States | Kept by |
|---|---|---|---|
| Take | One sung recording or import with everything the singer made of it. With more tracks, the singer calls it a song | recorded or imported, analysed, arranged, deleted | the take folder on the device |
| Analysis | What the app heard in a take: pitch trace, tuning, sung notes, key and tempo candidates | missing, ready | the take |
| Sung note | One note with a start, an end and a pitch | – | the analysis |
| Key | A tonic with major or minor, estimated or chosen | estimated, chosen | the take |
| Chord lane | The chords over time | from the melody, from a song, edited | the take |
| Song | An imported track used only to find chords | none, aligned, nudged | the take |
| Style | A named set of harmony voices and their rules | – | the app |
| Voice | One harmony part of a style | playing, muted, soloed | the take's mix |
| Arrangement | The planned notes of every voice for one take | – | made again when needed |
| Stem | The rendered sound of one voice | – | a cache, made again when needed |
| Tune | How far and how fast the lead moves to the key | off, on | the take |
| Effect | A preset that colours the lead or the harmonies, with an amount and a size | off, on | the take |
| Track | One line of a song: a voice, a sound, drums or an instrument | playing, muted, soloed | the take |
| Clip | A stretch of a recording at a place on the timeline | – | the track |
| Pattern | One bar of drum steps | – | the drum track |
| Part | The notes of an instrument track | – | the track |
| Score | Every voice as written notes with bars and chords | – | made again when needed |

Seams: the microphone; the system file picker; the share sheet; the Files app, which shows the take folder; the Basic Pitch model, which turns audio into note events; and the `Documents/VoxHarmony/` folder that 0.3.0 wrote.

## Journeys

- **UJ-1 — From chorus to stack.** Ana records a chorus on her phone (E01). The app shows her notes as mi, re, do and names the key (E02). She picks Pop + Pentatonic and hears herself above and below the melody (E03). She turns the lower voice down and shares an M4A (E03).
- **UJ-2 — The right chords.** Ben imports an old voice memo (E01). The app proposes three chord progressions for the melody (E04). Ben swaps one chord, and the harmony follows it (E04). He chooses Acapella Triad (E05) and exports the stems for his own mix (E03).
- **UJ-4 — A whole song.** Dani tunes the lead a little and puts the harmonies in a great hall (E07). Dani adds a second verse on a new track over the count-in (E09), a beat, and a bass and keys that follow the chords (E10). The choir gets the score as a PDF, and Cubase opens the project with every part in place (E08).
- **UJ-3 — Over a real song.** Cara sings a cover and imports the song it belongs to (E04). The app lines the two up and reads the chords from the song. She chooses Jazz Color, adds an improvised line, does not like it, and re-rolls it (E05).

## Capabilities Matrix

| ID | Capability | Owning Epics | OKRs Moved |
|---|---|---|---|
| CAP-1 | **Takes:** record, import, keep and play sung takes | E01 | – |
| CAP-2 | **Listening:** read pitch, tuning, notes, key and tempo | E02 | OKR-4, OKR-5, OKR-7 |
| CAP-3 | **Harmony planning:** choose harmony notes by style, key and chord | E03, E05 | – |
| CAP-4 | **Own-voice rendering:** sing the planned notes with the singer's voice | E03 | OKR-1, OKR-2, OKR-3, OKR-7 |
| CAP-5 | **Mix and export:** balance the voices and share the result | E03 | – |
| CAP-6 | **Chords:** find, show and edit chords from the melody or a song | E04 | OKR-6 |
| CAP-7 | **Jazz improvisation:** add moving lines that respect key and chords | E05 | – |
| CAP-8 | **Ready for everyone:** every screen on iPhone and iPad, accessible and documented | E06 | – |
| CAP-9 | **Effects:** tune the lead to the key and colour the voices | E07 | OKR-3 |
| CAP-10 | **Score and exchange:** read the arrangement as a score and take it to other programs | E08 | – |
| CAP-11 | **Multitrack:** build a song from several tracks and record over it | E09 | – |
| CAP-12 | **Beats and instruments:** add drums, instruments and a backing from the chords | E10 | – |
| CAP-13 | **Karaoke:** sing to any song with lyrics, a pitch guide and points | E11 | – |
| CAP-14 | **Video:** film every part and make one video of them | E11 | – |

## Epic map

### E01: Studio base

Owns CAP-1. A singer records or imports a take, plays it back and finds it again later, in the branded app. Every push produces an IPA that can be installed. Done when a build from this repository opens, records, imports, lists and plays. Needs nothing.

Saved for this epic: "add branding"; keep "VoxHarmony Studio — by Rey", the indigo-to-purple look and the bundle ID, so the app replaces 0.3.0 and finds its recordings.

### E02: Listening

Owns CAP-2 and moves OKR-4, OKR-5 and OKR-7. A singer sees the notes they sang, by name and in solfège, with the key and tempo. Done when a sung scale reads do, re, mi in the right key. Needs takes from E01.

Saved for this epic: "i want key detection"; "take note of key and scale"; warn when an import already holds several voices.

### E03: Your voice in harmony

Owns CAP-4 and CAP-5 and starts CAP-3. Moves OKR-1, OKR-2, OKR-3 and OKR-7. A singer hears the melody with harmonies in their own voice, balances them and shares the result. Done when mi–re–do comes back as sol–fa–mi above and do–la–sol below, still sounding like the singer. Needs notes and key from E02.

Saved for this epic: "solfege harmony"; "to harmonize mi-re-do with sol-fa-mi the pentatonic alternative would be do-la-sol but this both can be combined as lower and upper harmony".

### E04: Chords

Owns CAP-6 and moves OKR-6. A singer sees chords for the melody, corrects them, or takes them from the real song. Done when changing a chord changes the harmony. Needs the harmony planner from E03.

Saved for this epic: "can you detect chords like suno from melody alone"; "its great if you can determine the chord progression from melody alone and also with chords"; Auto Chords and Song-Aware Chords; three alternatives with confidence.

### E05: Styles

Owns CAP-7 and completes CAP-3. A singer chooses among thirteen styles, four of them learned from the owner's samples and three for whole a cappella groups, and can add improvised lines and a beatbox. Done when each sample style reproduces the interval pattern measured in its sample. Needs chords from E04.

Saved for this epic: "i want pop songs harmony but can also add jazz improvisation but take note of key and scale"; "use attached files for sample harmonies"; "implement all features first focusing on acapella".

### E07: Effects

Owns CAP-9 and moves OKR-3. A singer tunes the lead to the key and gives the lead and the harmonies effects. Done when a flat take sounds in tune at full strength and every preset is heard in the export. Needs the shifter and the mixer from E03, and is built right after it.

Saved for this epic: "add autotune support and other effects found on smule". Smule sells studio reverb with a room size, level polish, a big reverb, a doubler, tuned pop, hard tune and voice types. The presets here do the same jobs under their own names.

### E09: Multitrack

Owns CAP-11. A singer builds a song from several tracks, edits clips on a timeline and records over the music. Done when a song with eight tracks plays and exports as heard, and every edit can be undone. Needs effects from E07 and every style from E05.

Saved for this epic: "can extend it to have like bandlab/fl studio/sibelius/pro tools/cubase support"; "i mean extend it to have daw features".

### E10: Beats and instruments

Owns CAP-12. A singer adds drums and instruments, or lets a backing follow the chords. Done when the demo take has a beat and a backing after three taps. Needs tracks from E09 and chords from E04.

### E11: Karaoke and video

Owns CAP-13 and CAP-14. A singer sings to any song with lyrics and points, films every part, and makes one video. Done when a karaoke take and a video of two parts are in time. Needs tracks and recording over the music from E09.

Saved for this epic: "add karaoke and acapella video recording feature". The owner chose all of it on 2026-12-25: imported songs, lyrics that light up, a pitch guide with points, live effects in headphones; and a grid of parts, one video with harmonies, and a karaoke video with lyrics. Video and live effects had been left out before.

### E08: Score and exchange

Owns CAP-10. A singer reads and prints the arrangement, and continues in another program. Done when each file passes a check by a tool the app does not use. Needs chords from E04 and instrument tracks from E10.

Saved for this epic: BandLab for iOS takes single WAV and MIDI files; FL Studio Mobile takes a ZIP archive and MIDI; Sibelius takes MusicXML; Pro Tools takes WAV and a MIDI tempo map; Cubase 14 and Cubasis open DAWproject.

### E06: Release 1.0

Owns CAP-8. The app works on every iPhone and iPad size, with VoiceOver and large text, and comes with a guide. Done when version 1.0.0 is published as an IPA. Needs every epic above.

The build order is E01, E02, E03, E07, E04, E05, E09, E10, E08, E11, E06. E01 comes first, because every other epic needs a take and a build to check it in. E04 is the least certain: a melody alone never proves its chords.

## Deferred decisions and risks

| ID | Question | Settled by | Needed by |
|---|---|---|---|
| OQ-1 | How far may a voice be humanised before it sounds loose? | E03, then the owner by listening | E03 |
| OQ-2 | Which chord proposals feel right for songs the owner sings? | the owner by listening | E04 |
| OQ-3 | Which built-in instruments and drum sounds are good enough to keep? | the owner by listening | E10 |

| Risk | What is done about it |
|---|---|
| The builder cannot hear the result | Every audio claim is measured twice, in core tests and with separate tools. The owner gets a listening checklist after E03 and at 1.0 |
| Breathy or noisy singing has no clear pitch | Those moments pass through softly, unshifted |
| The app can only be compiled on macOS | Music and audio logic lives in a package tested on Linux; CI compiles and runs the app |
| Mac runners run out of capacity | The workflow runs on Intel runners |
| A workstation is a large field | Each epic ships by itself, in build order, and the app is useful after every one of them |
