## ADDED Requirements

### Requirement: Pitch trace
WHEN a take is analysed, the app SHALL place at least 95 % of voiced frames within 20 cents of the sung pitch. (E02-REQ-01)

#### Scenario: Pitch trace
- **GIVEN** synthetic singing with vibrato, slides and breath, 80 to 900 Hz
- **THEN** at least 95 % of voiced frames within 20 cents

### Requirement: Tuning
WHEN a take is analysed, the app SHALL measure the singer's tuning offset to within 5 cents. (E02-REQ-02)

#### Scenario: Tuning
- **GIVEN** the same melody at −40, −18, 0 and +35 cents
- **THEN** offset within 5 cents each time

### Requirement: Sung notes
WHEN a take is analysed, the app SHALL list its sung notes with start, end and pitch. (E02-REQ-03)

#### Scenario: Sung notes
- **GIVEN** eight written melodies
- **THEN** same pitches in the same order, starts within 60 ms

### Requirement: Repeated notes
WHEN one pitch is sung twice with a new attack, the app SHALL list two sung notes. (E02-REQ-04)

#### Scenario: Repeated notes
- **GIVEN** do do do, with and without a gap
- **THEN** three notes

### Requirement: Note view
The note view SHALL draw the waveform, the pitch trace and the sung notes against time. (E02-REQ-05)

#### Scenario: Note view
- **GIVEN** the demo take
- **THEN** waveform, trace and notes drawn

### Requirement: Several voices
IF several voices sound together in a take, THEN the app SHALL warn that harmonies work best with one voice. (E02-REQ-06)

#### Scenario: Several voices
- **GIVEN** one voice; three voices together
- **THEN** no warning; warning

### Requirement: No melody
IF a take holds no steady pitch, THEN the app SHALL explain which recordings work. (E02-REQ-07)

#### Scenario: No melody
- **GIVEN** noise; silence
- **THEN** the message from EXPERIENCE.md

### Requirement: Without the model
IF the Basic Pitch model cannot run, THEN the app SHALL find the sung notes from the pitch trace alone. (E02-REQ-08)

#### Scenario: Without the model
- **GIVEN** analysis with no note events
- **THEN** the same notes for clean singing

### Requirement: Analysis time
WHEN a 60-second take ends, the app SHALL finish its analysis within 10 seconds. (E02-REQ-09)

#### Scenario: Analysis time
- **GIVEN** a 60-second take
- **THEN** under 10 s in a release build

### Requirement: Key candidates
WHEN a take is analysed, the app SHALL show the three likeliest keys with a confidence each. (E02-REQ-10)

#### Scenario: Key candidates
- **GIVEN** public-domain folk songs, each in 12 keys
- **THEN** the right key first for at least 90 %, confidences sum to at most 100 %

### Requirement: Key choice
WHEN the singer picks a key, the app SHALL use that key until the singer picks another. (E02-REQ-11)

#### Scenario: Key choice
- **GIVEN** pick G major, analyse again, restart
- **THEN** g major is still in use

### Requirement: Solfège
The note view SHALL label each sung note with its movable-do syllable in the key in use. (E02-REQ-12)

#### Scenario: Solfège
- **GIVEN** c major scale; D♭ in C major
- **THEN** do to do; ra or di

### Requirement: Tempo
WHEN a take is analysed, the app SHALL estimate its tempo and first beat with a confidence. (E02-REQ-13)

#### Scenario: Tempo
- **GIVEN** melodies sung at 72, 96 and 128 beats per minute
- **THEN** tempo within 3 %, or half or double of it

### Requirement: Tempo choice
WHEN the singer sets or taps a tempo, the app SHALL use that tempo until the singer changes it. (E02-REQ-14)

#### Scenario: Tempo choice
- **GIVEN** tap at 100 beats per minute; type 88
- **THEN** tempo in use within 2 %; exactly 88

### Requirement: No beat
IF the tempo confidence is below 50 %, THEN the tempo chip SHALL read "Free". (E02-REQ-15)

#### Scenario: No beat
- **GIVEN** free singing without a beat
- **THEN** the chip reads "Free"
