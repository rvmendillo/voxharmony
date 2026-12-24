## ADDED Requirements

### Requirement: Staves
The score SHALL show the lead and every harmony voice on its own staff with clef, key and metre. (E08-REQ-01)

#### Scenario: Staves
- **GIVEN** the public-domain songs, sung with human timing
- **THEN** the written pitches, values, rests and ties

### Requirement: Note values
The score SHALL round the sung notes to the beat, down to sixteenths. (E08-REQ-02)

#### Scenario: Note values
- **GIVEN** the public-domain songs, sung with human timing
- **THEN** the written pitches, values, rests and ties

### Requirement: Chords and syllables
The score SHALL print chord symbols above the lead with solfège syllables below each staff. (E08-REQ-03)

#### Scenario: Chords and syllables
- **GIVEN** the demo take with chords
- **THEN** symbols and syllables at their notes

### Requirement: Follow
WHILE the song plays, the score SHALL mark the bar that sounds. (E08-REQ-04)

#### Scenario: Follow
- **GIVEN** play the demo take
- **THEN** the marked bar moves

### Requirement: PDF
WHEN the singer shares the score, the app SHALL write it as a PDF file. (E08-REQ-05)

#### Scenario: PDF
- **GIVEN** share the score
- **THEN** a PDF whose text holds title and chords
