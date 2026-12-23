## ADDED Requirements

### Requirement: Tune
WHEN the singer turns on Tune, the app SHALL move each sung note toward the nearest note of the key in use. (E07-REQ-01)

#### Scenario: Tune
- **GIVEN** notes 40 cents flat at strengths 0, 50 and 100 %
- **THEN** 40, 20 and 0 cents left, within 5 cents

### Requirement: Tune strength
The Tune strength SHALL set the share of the distance that is corrected, from 0 to 100 %. (E07-REQ-02)

#### Scenario: Tune strength
- **GIVEN** notes 40 cents flat at strengths 0, 50 and 100 %
- **THEN** 40, 20 and 0 cents left, within 5 cents

### Requirement: Tune speed
The Tune speed SHALL set the time a note takes to reach its target, from 0 to 200 ms. (E07-REQ-03)

#### Scenario: Tune speed
- **GIVEN** a step of one tone at speeds 0, 50 and 200 ms
- **THEN** the time to 63 % of the step follows the speed

### Requirement: Vibrato
WHILE the Tune speed is 80 ms or more, the app SHALL keep at least 70 % of the vibrato depth. (E07-REQ-04)

#### Scenario: Vibrato
- **GIVEN** vibrato of 50 cents at 100 ms
- **THEN** at least 35 cents left

### Requirement: Hard tune
WHILE the Tune speed is 0 ms at full strength, the app SHALL hold each note within 10 cents of its target. (E07-REQ-05)

#### Scenario: Hard tune
- **GIVEN** a slide and vibrato at 0 ms
- **THEN** within 10 cents of the scale notes, outside the first 20 ms of a note

### Requirement: Harmonies follow
WHILE Tune is on, the harmony voices SHALL follow the tuned lead. (E07-REQ-06)

#### Scenario: Harmonies follow
- **GIVEN** a lead 40 cents flat with Pop Solfège
- **THEN** thirds between tuned lead and voice, within 10 cents

### Requirement: Kept with the take
WHEN a take is opened again, the app SHALL restore its Tune settings with its effects. (E07-REQ-12)

#### Scenario: Kept with the take
- **GIVEN** choose, close, open
- **THEN** the same settings and the same sound
