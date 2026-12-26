---
name: VoxHarmony Studio
status: final
updated: 2026-12-23
sources:
  - ../prd-voxharmony/prd-voxharmony.md
---

# VoxHarmony Studio — Experience

`DESIGN.md` holds the look. This file holds the behaviour.

## Foundation

A native SwiftUI app for iOS 17 and later, on iPhone and iPad, in light and dark. System navigation, system gestures, system text sizes. One take is open at a time.

## Information Architecture

| Surface | Reached from | Purpose |
|---|---|---|
| Takes | App open | The brand, Record, Import, and every take, newest first |
| Recorder | Record on Takes | Full-screen sheet: level, time, Stop |
| Studio | A take, or a finished recording or import | See the notes, choose a style, balance the voices, export |
| Key | Key chip in the Studio | Three likeliest keys with their confidence, and all 24 keys |
| Tempo | Tempo chip in the Studio | Tempo, tap, half and double, first beat |
| Chords | Chord lane or chord chip in the Studio | Three progressions, any single chord, Melody or Song |
| Effects | Effects in the Studio | Tune for the lead, effect presets for the lead and the harmonies |
| Timeline | Tracks in the Studio | Tracks and clips, recording over the music |
| Beat | A drum track | Step sequencer |
| Piano roll | An instrument track, or a harmony voice | Notes to add, move and stretch |
| Score | Score in the Studio | Staves with chord symbols and solfège |
| Export | Export in the Studio | M4A, WAV or stems, a score, and files for BandLab, FL Studio, Sibelius, Pro Tools and Cubase |
| About | Info button on Takes | Version, privacy, licences, guide |

On iPhone the Studio opens on top of Takes. On iPad, Takes is the sidebar and the Studio the detail. Sheets are one level deep, never two.

## Studio

From top to bottom on iPhone in portrait: chord lane, note view, transport, chips (key, tempo, chords, effects), styles, voices. In landscape and on iPad, the first three stay in view on the left while the rest scrolls on the right.

- The note view scrolls sideways and follows the playhead while playing. A pinch changes the time scale. A tap moves the playhead. A drag while playing stops the following until the next tap or play.
- The transport names the note at the playhead, for example "mi · E4".
- Play starts at once with whatever is ready. A new style replaces the harmony as soon as its voices are rendered, without stopping playback.
- Every change is saved as it is made. There is no Save button.

## Timeline

The Studio has three views of the same song: **Voice**, **Tracks** and **Score**. Voice is the one that opens, and a singer who only wants harmonies never has to leave it.

- Tracks lie under each other: the lead, its harmonies as one group, then added tracks. Each has a head with symbol, name, mute and solo. A tap on the head opens its strip with level, pan and effect.
- A tap selects a clip. The bar below then offers Split, Duplicate, Fade, Level and Delete. Drag the middle to move it, an edge to trim it.
- Snap is on. Its button turns it off. A pinch changes the time scale.
- Add offers Record, Sound, Beat, Instrument and Backing.
- Undo and Redo are always in the toolbar, with the name of the change for VoiceOver.
- Recording over the music counts in one bar with large numbers, then the new clip grows at the playhead.

## Score

- One staff for the lead and one for each harmony voice, joined by bar lines. Chord symbols above, solfège below.
- The bar that sounds is tinted, and the page follows it. A tap on a bar moves the playhead there.

## Karaoke

**Karaoke** on the first screen opens the songs. A song page has *Sing* at the top, then the choices for this time, the lyrics and the guide. Lyrics are pasted or imported. For times, the song plays and one large button is tapped at the start of each line. *One line back* repairs a slip.

On the stage, three seconds pass before the song starts. The line that is sung is larger and bolder than the others. The guide runs from right to left, and the own pitch is drawn beside the note in the nearest octave, so that nobody has to sing in the octave of the original. After the song: the points, the best so far, and two ways on, *Open in the Studio* and *Back to the song*. The take is kept in both cases.

## Video

**Video** on the first screen films a new take, and **Film a part** in the track menu films another part to the music. Both show the camera picture first. Nothing is recorded before *Start*. In the Studio, *Video* in the share menu shows where each part will stand, makes the film and plays it. It is shared only from there. A muted part is not in the picture.

## Voice and Tone

| Do | Don't |
|---|---|
| "Listening to your melody" | "Processing audio…" |
| "Probably D♭ major, 84 %" | "Key: Db maj" |
| "This take already has several voices. Harmonies work best with one." | "Polyphonic input detected" |
| "No steady melody found. Try a take with one voice and little background sound." | "Error: noStablePitch" |
| Short, complete sentences, in the singer's words | Exclamation marks, jokes, blame |

Notes use ♭ and ♯. Solfège is do, re, mi, fa, sol, la, ti, with di, ri, fi, si, li going up and te, le, se, me, ra going down for notes outside the scale.

## Component Patterns

| Component | Behaviour |
|---|---|
| Record button | Asks for the microphone the first time. While recording, Stop is the only action |
| Import | Accepts any audio or video file the system can read. Copies the sound and leaves the original alone |
| Take row | Opens the take. Swipe or context menu to rename and delete. The original is shared from the Studio or the context menu |
| Key chip | Shows the key in use: "Probably C major, 91 %" above 50 %, "Maybe C major, 42 %" below. A lock symbol means the singer chose it |
| Tempo chip | Shows beats per minute and beats in a bar. "Free" when the app is not sure of a beat |
| Tempo sheet | Half, Double and the bar line change how the heard beats are counted, and they go on following the singing. A tapped or set tempo makes even beats |
| Chord chip | Tap to see the three best chords for that spot, then every chord in the key, then any chord |
| Style card | Tap to hear it. Jazz styles show Re-roll |
| Voice strip | Level, pan, mute, solo. Double-tap a slider to reset it. Changes are heard at once |
| Tune | Off, Gentle, Pop and Hard set strength and speed together; both sliders stay open for a finer choice. The note view shows the tuned line over the sung one |
| Effect card | Tap to hear it, tap again to turn it off. Amount, and Size where there is a room |
| Export | Shows progress, then the share sheet |
| Step grid | One row for each drum, sixteen steps. A tap sets a step, a second tap makes it louder, a third clears it |
| Piano roll | Tap an empty place to add a note, drag it to move, drag its end to stretch, tap it to remove. Notes of the key are tinted |
| Backing card | Tap to hear it with the chords of this song |
| Program row | Names the program, lists its files in a line, and shows two or three steps for opening them there |

## State Patterns

| State | Surface | Treatment |
|---|---|---|
| No takes yet | Takes | "Sing something." with Record and Import |
| Microphone refused | Takes | "VoxHarmony cannot use the microphone." with Open Settings; Import still works |
| Listening | Studio | Waveform at once, then a progress line: "Listening to your melody" |
| Voices rendering | Studio | The style card shows progress. Lead playback keeps working |
| Several voices heard | Studio | A note above the chips. Nothing is blocked |
| No melody found | Studio | An explanation and Play for the original. Styles are off |
| Unsure key or chord | Studio | The confidence in words and numbers, dotted outline |
| Recording interrupted | Takes, once the recorder has closed | The sound so far is kept as a take, with "Recording stopped by a call or another app." |
| Ten minutes recorded | Takes, once the recorder has closed | Recording stops there and the take is kept |
| File longer than ten minutes | Takes | Nothing is added; the singer is asked for a shorter part |
| No space for an import | Takes, Tracks, Chords, Karaoke | "The sound could not be copied. Check the space on this device." and the reason that the system gives |
| Sound cannot start | Studio | "Another app or a call may be using it. Try again in a moment." |
| File cannot be opened | Takes, Tracks, Chords, Karaoke | "The file could not be opened." and the reason that the system gives |
| File cannot be read | Takes | "That file has no sound VoxHarmony can read." |
| Music on the speaker | Recording over the music | "Use headphones, or the music will be in your recording." Recording is still possible |
| Storage full | Export | "Not enough space on this device." No partial file is left |

## Interaction Primitives

- Tap acts, swipe reveals, pinch scales time. No long-press-only actions.
- Deleting always asks first and names the take.
- Playing stops when headphones are pulled out, and pauses for a call.
- Nothing moves on its own except the playhead, the level meter and progress.

## Accessibility Floor

- Every control has a VoiceOver label, value and hint where the action is not plain from the name. Sliders are adjustable by swipe.
- The note view is one VoiceOver element that reads the current note, for example "mi, D♭ 4, 1.2 seconds", and moves note by note.
- Text follows Dynamic Type up to the largest accessibility size. Rows stack rather than cut words.
- Tap targets are at least 44 points.
- Reduce Motion stops the note view from gliding; it jumps a page at a time.
- Voices are told apart by symbol and name as well as colour.

## Key Flows

### UJ-1 — From chorus to stack

1. Ana opens the app and taps Record. She sings, then taps Stop.
2. The Studio opens. The waveform is there; seconds later her notes appear as mi, re, do. The key chip says "Probably C major, 91 %".
3. Pop + Pentatonic is already chosen. She taps Play.
4. **Climax:** she hears herself above and below her own melody.
5. She lowers the lower voice, taps Export, picks M4A and sends it.

If no melody is found, the Studio says what kind of take works, and her recording is kept.

### UJ-2 — The right chords

1. Ben taps Import and picks a voice memo.
2. In the Studio he opens the chord lane and compares three progressions.
3. He taps the second G and picks Em instead.
4. **Climax:** the harmony changes there and nowhere else.
5. He chooses Acapella Triad and exports stems.

### UJ-4 — A whole song

1. Dani opens Effects, sets Tune to Gentle and picks Great Hall for the harmonies.
2. In Tracks, Dani taps Add, then Record, hears the count-in and sings a second verse.
3. Add, then Beat, and a tap on four steps gives a drum pattern. Add, then Backing, brings bass and keys that follow the chords.
4. **Climax:** the song plays with everything in place.
5. Dani shares the score as a PDF with the choir, and the project with a computer that has Cubase.

If the take has no beat, the steps say that notes keep their sung times.

### UJ-3 — Over a real song

1. Cara opens a take, taps Chords, then Song, and picks the song's file.
2. The app lines the song up with her singing and reads its chords.
3. She chooses Jazz Color and plays it, then taps Re-roll.
4. **Climax:** a new improvised line, still in key.

If the song cannot be lined up, a nudge control appears with both sounds playing.
