# Review of E02, E03 and E07 (2026-12-24)

`bmad-review` with three lenses on `7f993ab..dc0ef73`, without the chord files, which belong to E04. Findings with the same cause are one row.

## Fixed

| Finding | Fix | Proof |
|---|---|---|
| Stems exported while voices are made read a voice that is not there and stop the app | `StudioModel` keeps sound, names and balance together; `Mixer.stem` is silent for a missing channel; Export waits for the voices | `testAnExportWhileVoicesAreMadeIsWhatIsHeard`, `testAStemThatDoesNotExistIsSilent` |
| A mix exported then has the name of the new style and the sound of the old one | the same | the same |
| Level, mute and effects wait for new voices | controls are always passed on, for the style that sounds | `testAMuteCountsWhileVoicesAreMade` |
| Going back to a style sings it again | the last two arrangements are kept for takes under three minutes | `testGoingBackToAStyleNeedsNoNewVoices` |
| Work goes on after the take is closed; the period search runs once per tap | `close()`, a stop sign for `PeriodMarks`, one shifter per take | `testAMuteCountsWhileVoicesAreMade` |
| The audio thread may free a mixer | replaced sounds are kept until the audio thread reports that it holds only the new one | `testAPausedPlayerLetsGoOfOldSounds` |
| The playhead stutters while a fader moves | a report is out of date only after a jump or a new sound | – |
| High sample rates need gigabytes; low ones fail as M4A | sound is read at 44.1 or 48 kHz, in blocks | `testFilesOfEveryRateAreRead`, `testOtherSampleRatesKeepThePitch` |
| Half and Double change their meaning after a new listening; a bar cannot start on a dropped beat; an unsure beat starts from 100 | `BeatChoice` keeps the tempo that was heard | `testAChosenTempoSurvivesANewListening`, `testABarStartsWhereTheSingerSaysAtHalfThePace` |
| New fields without a new version, so older builds drop them; one unknown choice hides the whole take | version 2, a list of fields for each version, tolerant reading | `testEveryFieldOfATakeBelongsToAVersion` |
| Balance set with VoiceOver is lost; a lifted finger can bring back an old value | the library saves after a second of rest and when the app leaves the screen; edits change the current value | `testAnUnfinishedChangeIsSavedToo` |
| Consonants reach 0.6 to 0.7 of the lead | only sung parts are brought to the singer's level | `testAnSIsHalfAsLoudInTheFinishedStem` |
| Hiss and room of silent harmonies are heard | the effect stops with the last audible voice | `testTheEffectOfSilentHarmoniesIsSilentToo` |
| Large rooms are cut off; a room that is turned off after the end clicks | up to 10 s of tail; a fade | `testEveryRoomHasFadedWhenItEnds`, `testARoomThatIsTurnedOffFadesAway` |
| The echo sounds different at other rates | its filter follows the rate | `testBlocksOfAnySizeGiveTheSameSound` and the fixed rates |
| A short high note is heard an octave too low | the range includes every pitch held for 80 ms | `testAShortHighNoteIsHeardInItsOctave`; 40 real singers: 96.5 % within a quarter tone |
| A stretch of singing is dropped, or marks run backwards | marks always rise | `testMarksAlwaysRise` |
| A singer in one channel is halved; inverted channels cancel | `AudioSamples.voice()` | `testTheSingerIsFoundInOneChannel` |
| A sample that is no number spoils the rest | removed when read | `testABrokenSampleDoesNoHarm` |
| Loud stems are cut off | stems are 32-bit float | `testALoudStemIsNotCutOff` |
| Every failed export blames the space; muted voices count as a failure; Done throws a running export away | the cause is named, rows are disabled, Cancel | `testACancelledExportLeavesNothingBehind` |
| Exports stay after sharing and after deleting the take | removed then, and at launch | `testDeletingATakeDeletesItsExports` |
| An effect destroys the singer's own Tune; the harmonies ignore theirs; amount 0 still tunes | own Tune comes back; the stronger one counts; 0 is off | `testMyTuneComesBackAfterAnEffect`, `testHarmoniesTakeTheStrongerTune` |
| The tuned line is missing in the note view | drawn over the sung one | picture |
| Licences are not shown in the app | a sheet on Takes | `testLicences` |
| A failed note model is remembered for good; it copies the whole take | not stored, asked again; only its windows are cut | `testAModelThatCannotRunOnlyCostsTheWarning`, `testAFewWindowsAreTheSameAsFromAll` |
| Taps are late with wireless headphones; system uptime needs a declared reason | output latency is taken off; `ContinuousClock` | – |
| A cancelled drag makes the next one jump | reset when the touch ends in any way | – |
| A damaged take cannot be shared from the studio | only Export waits | – |
| Core tests do not start with Swift 6.4 in CI; test jobs end without a reason; screen tests cannot start again after app tests | fallback in `check.sh`, a message, calls of their own | CI |
| Missing tests: filters, compressor, loudness gate, delay, stereo, bar length, stored analysis, note gestures, turning an effect off, half tempo | added | `HardeningTests`, app and screen tests |

## Not changed

- *Tune makes a stereo lead mono.* Moving two channels apart from each other costs twice the time, and a singer is nearly always one microphone. The sheet says so.
- *Muted voices get no stem.* That is meant, and the export sheet says so.
- *A debug build on a phone contains the test voice.* Only release builds leave the pipeline.
- *Note view cost grows with the take.* The outline's maximum is now kept. The rest is a pass over a few thousand notes per frame.

## Still open

The full `bmad-code-review` of these epics has not been run. The owner put it off on 2026-12-24.
