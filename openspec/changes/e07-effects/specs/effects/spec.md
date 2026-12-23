## ADDED Requirements

### Requirement: Effect presets
The app SHALL offer at least ten effect presets for the lead and for the harmony voices. (E07-REQ-07)

#### Scenario: Effect presets
- **GIVEN** every preset on a sung phrase
- **THEN** a changed sound, a level within 6 dB of the plain one, no clipping

### Requirement: Amount and size
WHILE the take plays, the app SHALL apply changes of effect amount or room size within 100 ms. (E07-REQ-08)

#### Scenario: Amount and size
- **GIVEN** move the amount while blocks are pulled
- **THEN** the change is in the next block

### Requirement: Voice types
WHEN the singer picks a deeper or brighter voice type, the app SHALL move the formants without moving the notes. (E07-REQ-09)

#### Scenario: Voice types
- **GIVEN** deep and bright voice types
- **THEN** formants moved by the chosen share, notes within 10 cents

### Requirement: Off means off
WHILE every effect is off, the mixer SHALL pass the voices unchanged. (E07-REQ-10)

#### Scenario: Off means off
- **GIVEN** all effects off
- **THEN** equal samples

### Requirement: No clicks
WHEN the singer changes an effect during playback, the mixer SHALL cross over within 50 ms. (E07-REQ-11)

#### Scenario: No clicks
- **GIVEN** switch presets on a steady tone
- **THEN** no step larger than the tone itself makes
