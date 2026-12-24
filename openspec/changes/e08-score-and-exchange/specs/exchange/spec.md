## ADDED Requirements

### Requirement: MusicXML
The MusicXML file SHALL hold each staff with key, metre, chord symbols and solfège syllables. (E08-REQ-06)

#### Scenario: MusicXML
- **GIVEN** the demo song
- **THEN** the right pitches and lengths per staff, chord symbols, syllables

### Requirement: MIDI
The MIDI file SHALL hold tempo, metre, key, chord names and one track for each part. (E08-REQ-07)

#### Scenario: MIDI
- **GIVEN** the demo song
- **THEN** tempo, metre, key, chord markers and one track per part

### Requirement: Lined-up stems
The app SHALL start every exported stem at the start of the song, with the same length and a time stamp. (E08-REQ-08)

#### Scenario: Lined-up stems
- **GIVEN** a song with four parts
- **THEN** same length, same start, a readable time stamp

### Requirement: Project
The DAWproject file SHALL hold the stems, notes, tempo, metre, levels and pans. (E08-REQ-09)

#### Scenario: Project
- **GIVEN** the demo song
- **THEN** valid against Project.xsd, with every stem inside

### Requirement: Steps
WHEN the singer picks a program, the app SHALL show which files it opens and how. (E08-REQ-10)

#### Scenario: Steps
- **GIVEN** the export sheet
- **THEN** bandLab, FL Studio, Sibelius, Pro Tools and Cubase, each with files and steps

### Requirement: No beat
IF the song has no beat, THEN the MIDI file SHALL keep the notes at their sung times. (E08-REQ-11)

#### Scenario: No beat
- **GIVEN** a song without a beat
- **THEN** note starts within 5 ms of the sung times

### Requirement: Safe names
IF a song name holds characters that a file system refuses, THEN the app SHALL replace those characters. (E08-REQ-12)

#### Scenario: Safe names
- **GIVEN** a song named "Ooh / Aah: 1?"
- **THEN** files with safe names
