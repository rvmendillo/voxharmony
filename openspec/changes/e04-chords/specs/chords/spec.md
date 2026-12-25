## ADDED Requirements

### Requirement: Auto Chords
WHEN a take is analysed, the app SHALL propose three chord progressions for its melody, ranked by confidence. (E04-REQ-01)

#### Scenario: Auto Chords
- **GIVEN** public-domain songs with songbook chords
- **THEN** the right chord in one of three proposals on at least 60 % of beats

### Requirement: Chord lane
The chord lane SHALL show the chosen progression above the sung notes. (E04-REQ-02)

#### Scenario: Chord lane
- **GIVEN** the demo take
- **THEN** chord names above their notes

### Requirement: One chord
WHEN the singer replaces a chord, the app SHALL keep that chord until the singer changes it. (E04-REQ-03)

#### Scenario: One chord
- **GIVEN** replace a chord, analyse again, restart
- **THEN** the chord is still there

### Requirement: Harmony follows
WHEN the singer changes a chord, the planner SHALL plan the harmony again with that chord. (E04-REQ-04)

#### Scenario: Harmony follows
- **GIVEN** c to Am under a held note
- **THEN** planned notes differ only there

### Requirement: Fit the chord
IF a scale-step harmony clashes with the chord under a held chord note, THEN the planner SHALL move that harmony to the next chord note. (E04-REQ-05)

#### Scenario: Fit the chord
- **GIVEN** sol over C with a third above; mi–re–do over C
- **THEN** do instead of ti; the signature rule unchanged

### Requirement: Unsure
IF the confidence of a chord is below 50 %, THEN its chip SHALL have a dotted outline. (E04-REQ-06)

#### Scenario: Unsure
- **GIVEN** a chord at 40 %
- **THEN** dotted outline and spoken as unsure

### Requirement: Song
WHEN the singer picks a song, the app SHALL read the chords and the beat of that song. (E04-REQ-07)

#### Scenario: Song
- **GIVEN** synthetic songs with known chords
- **THEN** the right chord on at least 85 % of beats

### Requirement: Line up
WHEN the song contains the same vocal, the app SHALL align the song with the take to within 50 ms. (E04-REQ-08)

#### Scenario: Line up
- **GIVEN** the vocal inside a song, 0 to 20 s later, with drums and chords
- **THEN** offset within 50 ms

### Requirement: Nudge
IF the alignment confidence is below 50 %, THEN the app SHALL offer a nudge control with both sounds playing. (E04-REQ-09)

#### Scenario: Nudge
- **GIVEN** a song without the vocal
- **THEN** nudge control shown

### Requirement: Melody or Song
WHEN the singer switches between Melody and Song, the app SHALL keep the edits of each. (E04-REQ-10)

#### Scenario: Melody or Song
- **GIVEN** edit both, switch back and forth
- **THEN** both edits kept

### Requirement: Song stays out
The app SHALL leave the song out of every mix and export. (E04-REQ-11)

#### Scenario: Song stays out
- **GIVEN** export with a song chosen
- **THEN** the song is not in the file

### Requirement: Chords in the take
WHEN the take itself holds chords, such as a guitar or a piano, the app SHALL read the chords from the take. (E04-REQ-12)

#### Scenario: Chords in the take
- **GIVEN** a synthetic voice over synthetic guitar chords
- **THEN** the right chord on at least 80 % of beats, and the melody still found

### Requirement: Chords on the beat
WHEN the singer changes the tempo or the bars, the app SHALL read the chords of a recording or a song again, so that they change on those beats. (E04-REQ-13)

#### Scenario: Chords on the beat
- **GIVEN** a guitar at 120, then a tempo of 71 in 3/4
- **THEN** every chord begins on a beat of the tempo in use
