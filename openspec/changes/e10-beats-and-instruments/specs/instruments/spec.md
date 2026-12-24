## ADDED Requirements

### Requirement: Piano roll
WHEN the singer adds, moves, stretches or removes a note in the piano roll, the app SHALL play the changed notes. (E10-REQ-05)

#### Scenario: Piano roll
- **GIVEN** add, move, stretch and remove notes
- **THEN** the rendered track follows

### Requirement: Instruments
The app SHALL offer at least five instruments, among them keys, bass and a pad. (E10-REQ-06)

#### Scenario: Instruments
- **GIVEN** C4 on each instrument
- **THEN** 261.6 Hz within 5 cents

### Requirement: Backing from chords
WHEN the singer picks a backing, the app SHALL play the chord lane with a bass and a chord instrument. (E10-REQ-07)

#### Scenario: Backing from chords
- **GIVEN** C, Am, F, G; then G to Em
- **THEN** bass roots and chord notes follow

### Requirement: Backing follows
WHEN a chord changes, the backing SHALL play the new chord. (E10-REQ-08)

#### Scenario: Backing follows
- **GIVEN** C, Am, F, G; then G to Em
- **THEN** bass roots and chord notes follow

### Requirement: Move a harmony note
WHEN the singer drags a harmony note in the piano roll, the app SHALL sing that note at the new pitch. (E10-REQ-10)

#### Scenario: Move a harmony note
- **GIVEN** move one harmony note up a tone
- **THEN** only that note changes, sung by the shifter

### Requirement: MIDI in
WHEN the singer imports a MIDI file, the app SHALL add an instrument track for each of its parts. (E10-REQ-11)

#### Scenario: MIDI in
- **GIVEN** a type 1 MIDI file with three parts
- **THEN** three tracks with the right notes
