# Review of E11 and the chords on the beat (2026-12-25)

The adversarial lens of `bmad-review`, by an independent reviewer, on `ca21e57..77d0ec5`: karaoke, film, video and E04-REQ-13. It also read the fixes of 0.12.1 (`bec40ea..ca21e57`), which only their own author had reviewed until then. Edge cases, intent and verification gaps followed on 2026-12-26, see below. The blind hunter has not read it.

Every finding was checked in the source. All were real, and one could not be decided.

| | Finding | Severity | Fix | Proof |
|---|---|---|---|---|
| 1 | After a failed start, the next try to film crashes: the microphone still had its tap | high | a new engine for each recording, and it cleans up when it fails | - |
| 2 | A film whose file could not be closed was deleted | high | a film with a picture in it stays | `testACameraThatStopsIsToldAndLosesNothing` |
| 3 | Nobody was told when the camera stopped | high | a notice at once and at the end | the same |
| 4, 14 | Films lay on their side with the rotation lock on, or right after changing the camera | high | the angle is watched, and set once more before the first picture | listening checklist |
| 5 | Saving lyrics with rests lost their times | high | lines are lined up with the old ones | `testTimesAreTapped` |
| 6 | Pulling out headphones moved the song by their delay | high | delays are kept from while the music ran | - |
| 7 | A locked screen ended the making of a video | high | the screen stays on; an interruption has words of its own | - |
| 8 | The camera stayed on after the microphone was refused | medium | closed | - |
| 9 | A take without its song, a full device and a cut song looked like a success | medium | the result says so | `testAKaraokeTakeThatEndsEarlyIsExplained` |
| 10 | The song page read every take again and again on the main thread | medium | once, beside it | - |
| 11 | A camera was made for every drawing of the screen | medium | made when it is needed | - |
| 12 | The live pitch came with the wrong time | medium | every block has its time | - |
| 13 | Old lyrics files turned into Chinese | medium | the encoding is found out | `testLettersOfOldFilesAreRead` |
| 15 | One good note gave a best of 100 for good | medium | a best needs the whole song | `testPointsFollowThePitch` |
| 16 | A film was lost when the app was closed by force | medium | written down while filming | `testAFilmIsFoundAgain` |
| 17 | The own voice could be played into a speaker | medium | no line out; a warning for USB | - |
| 18 | Short sound blocks stayed after karaoke | medium | set back for listening | - |
| 19 | Words in MIDI files were not read, so the wrong part could be the guide | low | read | `testAGuideComesFromMIDIAndFromATake` |
| 20 | Moved harmony notes of 0.12.0 were gone when an added track led. The review before had rejected this. | low | brought over | `testMovedNotesOfAnOlderBuildStayWithTheirLead` |
| 21 | An effect that was never heard was put on the take | low | only when it was heard | `testAKaraokeTakeThatEndsEarlyIsExplained` |
| 22 | A full device was not named when a video failed | low | named | - |
| 23 | After a crash of the audio service, filming failed until a restart | low | as 1 | - |
| 24 | Texts that promised too much: nine parts, songs of older builds, "Get ready" while saving | low | the sheet names parts without room; older songs are heard once more; own text | `testOnlyWhatIsHeardIsSeen` |
| 25 | The last seconds of a song of ten minutes were not heard | low | five seconds more are read | - |
| ? | Cancelling a film that never got a picture might crash | undecided | no longer done | - |

A line without a test needs a real camera, real headphones or a full device. The first three of these are on the listening checklist.

## Edge cases, intent and verification gaps (2026-12-26)

Two independent reviewers on `ca21e57..8e24ddb`. Checked in the source: all real.

| Finding | Severity | Fix | Proof |
|---|---|---|---|
| The tempo sheet started from the beat of the singing while a song was in use, so a change of the bars read the chords on a wrong tempo | high | `Take.heardBeats` | `testBarsAreSetOnTheBeatOfTheSong` |
| A tempo that was set gave even beats, which leave the players after a while. Measured on 180 guitar pieces with a tempo that is 1 % wrong: 25 % of the beats hit and 80.9 % of the time the right chord; kept on the strokes 94 % and 85.2 % | high | `SoundBeats.follow` | `testATempoThatWasSetIsKeptOnThePlayers` |
| One remark in a MIDI file beat a part named "Vocal"; words on a track of their own were lost; a file without a first tempo was read too fast or too slow | medium | a quarter of the notes needs words, and more | `testAGuideComesFromMIDIAndFromATake` |
| One line with a time deleted all lines without one | medium | they stay and wait for a time | `testTimesAreTapped` |
| One line back took the wrong time; a late tap left lines out of order | medium | the taps are remembered; later lines wait for a new time | the same |
| A guide longer than its song never allowed a best | medium | the end of the song counts | `testPointsFollowThePitch` |
| A film that cannot be read gave a dark place without a word | medium | an error | - |
| The words did not move with their song | medium | `Take.lyricsInUse` | `testTheWordsMoveWithTheirSong` |
| A karaoke take did not hold its points | medium | `Take.points`, shown in the list | `testSingingGivesATakeWithTheSongUnderIt` |
| Videos began with the three seconds of getting ready | medium | a switch, on at first | `testAVideoHoldsEveryPartInItsPlace` |
| The guide listed only takes that had been opened | medium | every take, heard when it is chosen | - |
| The end of a song was cut by the delay of wireless headphones; a stop before the song left an empty clip; `mm:ss:xx` was read as hours; notes played almost together gave the lower one; chords between slow beats; the first picture of a film could be miscounted; the step for the guide jumped | low | each at its place | `KaraokeTests`, `SoundChordTests` |

The fifteen gaps in the tests are closed by the tests above and by `testAPartThatIsFilmedIsInTheVideo`, `testAMicrophoneThatBeganLaterIsKnown`, `testTheCorrectionMovesTheSong`, `testEveryHeadphoneEffectExists`, `testLyricsAreTapped` and the renewed song in `ChordsTests`.
