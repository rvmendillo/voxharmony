## ADDED Requirements

### Requirement: Bass
WHILE a style with a bass plays, the bass SHALL sing the root of the chord at least eight semitones below the lead. (E05-REQ-12)

#### Scenario: Bass
- **GIVEN** test songs with chords
- **THEN** the root on held notes, eight semitones or more below the lead, and nobody below it

### Requirement: Whole group
WHILE Full Acapella plays, its four voices and the lead SHALL sing every note of the chord. (E05-REQ-13)

#### Scenario: Whole group
- **GIVEN** every chord of the key, with the lead on each of its notes
- **THEN** all notes of the chord sound

### Requirement: Humming
WHILE Humming Choir plays, its voices SHALL sing without consonants. (E05-REQ-14)

#### Scenario: Humming
- **GIVEN** a word with an s
- **THEN** the s is below a tenth of its level in a sung voice

### Requirement: Beatbox
WHERE the singer turns the beatbox on, the app SHALL place its hits on the beats in use. (E05-REQ-15)

#### Scenario: Beatbox
- **GIVEN** beats that breathe, in bars of two to seven
- **THEN** every hit lies on the beats

### Requirement: No beat
IF no steady beat was heard, THEN the beatbox SHALL follow the best guess and the app shall offer to set a tempo. (E05-REQ-16)

#### Scenario: No beat
- **GIVEN** a take without a steady beat
- **THEN** the hits follow the unsure beats, and a button opens the tempo
