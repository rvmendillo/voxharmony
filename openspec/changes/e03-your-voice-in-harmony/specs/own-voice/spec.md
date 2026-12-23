## ADDED Requirements

### Requirement: Vowel colour
WHEN a voice is shifted by up to 12 semitones, the shifter SHALL keep the first two formants within 10 %. (E03-REQ-04)

#### Scenario: Vowel colour
- **GIVEN** vowels a, e, i, o, u at 110 to 330 Hz, −12 to +12 semitones
- **THEN** first two formants within 10 %

### Requirement: Timing
WHILE humanising is off, the shifter SHALL keep each voice within 2 ms of the lead. (E03-REQ-05)

#### Scenario: Timing
- **GIVEN** a melody, humanising off
- **THEN** delay under 2 ms

### Requirement: Tuning
The shifter SHALL keep each voice within 10 cents of its planned pitch. (E03-REQ-06)

#### Scenario: Tuning
- **GIVEN** the same renders
- **THEN** median pitch error under 10 cents

### Requirement: Glide
WHEN the planned interval changes, the shifter SHALL glide to the new interval within 60 ms. (E03-REQ-07)

#### Scenario: Glide
- **GIVEN** a step between two notes
- **THEN** the interval moves within 60 ms, no jump above 1 semitone per 5 ms

### Requirement: Sounds without pitch
WHILE a sound has no clear pitch, the shifter SHALL copy that sound unshifted at half level or less. (E03-REQ-08)

#### Scenario: Sounds without pitch
- **GIVEN** a vowel, an s, a vowel
- **THEN** the s is unshifted and at most half as loud

### Requirement: Humanising
The renderer SHALL vary each voice by at most 15 ms in time with at most 8 cents in pitch. (E03-REQ-09)

#### Scenario: Humanising
- **GIVEN** one take rendered twice, then with a new seed
- **THEN** same samples twice, different with the new seed, inside the limits

### Requirement: Same every time
WHEN a take is opened again, the app SHALL render the same voices from the same seed. (E03-REQ-10)

#### Scenario: Same every time
- **GIVEN** one take rendered twice, then with a new seed
- **THEN** same samples twice, different with the new seed, inside the limits

### Requirement: Render time
WHEN the singer taps a style on a 60-second take, the app SHALL play its voices within 10 seconds. (E03-REQ-12)

#### Scenario: Render time
- **GIVEN** a 60-second take, four voices
- **THEN** under 10 s in a release build
