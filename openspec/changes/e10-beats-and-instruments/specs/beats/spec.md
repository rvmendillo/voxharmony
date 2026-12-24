## ADDED Requirements

### Requirement: Step sequencer
The drum track SHALL hold patterns of sixteen steps for at least eight drum sounds. (E10-REQ-01)

#### Scenario: Step sequencer
- **GIVEN** patterns A and B on alternate bars
- **THEN** hits at the right times

### Requirement: Patterns
The singer SHALL place up to four different patterns on the bars of a song. (E10-REQ-02)

#### Scenario: Patterns
- **GIVEN** patterns A and B on alternate bars
- **THEN** hits at the right times

### Requirement: Swing
The Swing control SHALL delay every second step by up to a third of a step. (E10-REQ-03)

#### Scenario: Swing
- **GIVEN** swing at 0 and at full
- **THEN** second steps on time, then a third of a step late

### Requirement: Free sounds
The app SHALL play instruments from sounds whose licence allows it, and the build shall fetch them, so that none is in the repository. (E10-REQ-04)

#### Scenario: Free sounds
- **GIVEN** every drum and instrument
- **THEN** a sound with the expected pitch or noise

### Requirement: Follow the tempo
WHEN the tempo changes, the drum and instrument tracks SHALL keep their notes on the same beats. (E10-REQ-09)

#### Scenario: Follow the tempo
- **GIVEN** 120 to 90 beats per minute
- **THEN** hits stay on their beats
