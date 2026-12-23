## ADDED Requirements

### Requirement: Record over the music
WHILE the singer records in a song, the app SHALL play the other tracks. (E09-REQ-13)

#### Scenario: Record over the music
- **GIVEN** a microphone that hears the click with a known delay
- **THEN** the recording is placed within 10 ms

### Requirement: In time
The app SHALL place a new recording within 10 ms of the music it was sung to. (E09-REQ-14)

#### Scenario: In time
- **GIVEN** a microphone that hears the click with a known delay
- **THEN** the recording is placed within 10 ms

### Requirement: Count-in
WHEN a recording in a song starts, the app SHALL count in one bar at the tempo of the song. (E09-REQ-15)

#### Scenario: Count-in
- **GIVEN** record at 90 beats per minute in 3/4
- **THEN** three clicks, then the recording starts

### Requirement: Metronome
WHILE the metronome is on, the app SHALL click on every beat, with an accent on the first of each bar. (E09-REQ-16)

#### Scenario: Metronome
- **GIVEN** two bars of 4/4
- **THEN** eight clicks on the beats, two accents

### Requirement: Headphones
IF the music would play through the speaker during a recording, THEN the app SHALL advise headphones. (E09-REQ-17)

#### Scenario: Headphones
- **GIVEN** speaker and headphone routes
- **THEN** advice only for the speaker
