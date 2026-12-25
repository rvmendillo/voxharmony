## ADDED Requirements

### Requirement: Songs
WHEN the singer adds a sound file or a video, the app SHALL keep its sound in a list of songs until the singer deletes it. (E11-REQ-01)

#### Scenario: Songs
- **GIVEN** add a stereo song and restart
- **THEN** it is in the list with its length

### Requirement: Singer down
WHERE a song differs between its sides, the app SHALL offer to turn down what stands in the middle, and shall keep the bass. (E11-REQ-02)

#### Scenario: Singer down
- **GIVEN** a voice in the middle, a bass in the middle, an instrument on one side
- **THEN** the voice falls by 26 dB, the others stay

### Requirement: Lyrics in
The app SHALL read lyrics from an LRC file, from a text file and from typed text. (E11-REQ-03)

#### Scenario: Lyrics in
- **GIVEN** an LRC file with repeats, an offset and word times
- **THEN** the lines in order at their times

### Requirement: Lyrics in time
WHILE a song with timed lyrics plays, the app SHALL mark the line that is sung. (E11-REQ-04)

#### Scenario: Lyrics in time
- **GIVEN** three lines with times
- **THEN** the right line at every time

### Requirement: Pitch guide
WHERE a song has a guide from a MIDI file or a take, the app SHALL show its notes and the pitch that is sung. (E11-REQ-05)

#### Scenario: Pitch guide
- **GIVEN** a MIDI file with chords and a named melody
- **THEN** the melody as the guide

### Requirement: Points
WHEN a song with a guide ends, the app SHALL show 0 to 100 points for the notes that were hit, in any octave. (E11-REQ-06)

#### Scenario: Points
- **GIVEN** the right notes, an octave lower, a tone beside, and silence
- **THEN** 100, 100, 0 and 0 points

### Requirement: A take from karaoke
WHEN the singer stops, the app SHALL keep the voice as a take with the song as a track under it, to within 10 ms. (E11-REQ-07)

#### Scenario: A take from karaoke
- **GIVEN** sing to a song until it ends
- **THEN** a take with the song at the place where it was heard

### Requirement: Hear yourself
WHERE wired headphones are plugged in, the app SHALL play the own voice back with the chosen effect while it records the voice without it. (E11-REQ-13)

#### Scenario: Hear yourself
- **GIVEN** room, hall and echo
- **THEN** the take starts with the same effect
