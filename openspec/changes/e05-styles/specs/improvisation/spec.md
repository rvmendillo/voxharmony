## ADDED Requirements

### Requirement: Improvised line
WHEN a sung note lasts at least one beat, the improvised voice SHALL move through chord and scale notes. (E05-REQ-09)

#### Scenario: Improvised line
- **GIVEN** a held note of two beats; short notes
- **THEN** a run of at least three notes; no run

### Requirement: In key
The improvised voice SHALL start and end every run on a chord note. (E05-REQ-10)

#### Scenario: In key
- **GIVEN** a thousand seeded runs
- **THEN** all start and end on a chord note

### Requirement: Re-roll
WHEN the singer taps Re-roll, the app SHALL replace the improvised line with a new one. (E05-REQ-11)

#### Scenario: Re-roll
- **GIVEN** two seeds
- **THEN** different lines; the same seed gives the same line
