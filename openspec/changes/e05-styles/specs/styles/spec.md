## ADDED Requirements

### Requirement: Acapella Triad
WHILE Acapella Triad plays, its two voices SHALL complete a close three-note chord under the lead. (E05-REQ-01)

#### Scenario: Acapella Triad
- **GIVEN** test melodies with chords
- **THEN** lead and voices are three different chord notes within an octave on chord notes

### Requirement: Choir Stack
WHILE Choir Stack plays, its voices SHALL build a second-inversion chord with octave doubles. (E05-REQ-02)

#### Scenario: Choir Stack
- **GIVEN** the same
- **THEN** gaps of a fourth then a third, and an octave double

### Requirement: Open Tides
WHILE Open Tides plays, its voices SHALL sing more fourths and fifths than thirds. (E05-REQ-03)

#### Scenario: Open Tides
- **GIVEN** the same
- **THEN** fourths and fifths outnumber thirds

### Requirement: Pentatonic Parallel
WHILE Pentatonic Parallel plays, neighbouring voices SHALL stay two pentatonic steps apart. (E05-REQ-04)

#### Scenario: Pentatonic Parallel
- **GIVEN** pentatonic melodies
- **THEN** two pentatonic steps between neighbours on at least 90 % of notes

### Requirement: Learned pattern
WHEN a sample style sings the test melodies, its interval shares SHALL lie within 15 points of its sample. (E05-REQ-05)

#### Scenario: Learned pattern
- **GIVEN** the measured shares
- **THEN** each share within 15 points

### Requirement: Wide Halo
The app SHALL offer Wide Halo with its 0.3.0 voices, levels and pans. (E05-REQ-06)

#### Scenario: Wide Halo
- **GIVEN** the style list
- **THEN** four voices with the 0.3.0 levels and pans

### Requirement: Jazz Color
WHILE Jazz Color plays, its voices SHALL sing thirds, sevenths or ninths of the chord in use. (E05-REQ-07)

#### Scenario: Jazz Color
- **GIVEN** test melodies with seventh chords
- **THEN** only thirds, sevenths and ninths on held notes

### Requirement: Pop + Jazz
The app SHALL offer Pop + Jazz with a scale third above and jazz notes around the lead. (E05-REQ-08)

#### Scenario: Pop + Jazz
- **GIVEN** the style list
- **THEN** three voices with the 0.3.0 levels and pans
