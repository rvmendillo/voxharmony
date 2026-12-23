## ADDED Requirements

### Requirement: Style
WHEN the singer taps a style, the app SHALL play the take with the voices of that style. (E03-REQ-01)

#### Scenario: Style
- **GIVEN** tap each style
- **THEN** lead plus the voices of that style

### Requirement: Signature rule
WHEN mi–re–do is sung in a major key, Pop + Pentatonic SHALL answer sol–fa–mi above with do–la–sol below. (E03-REQ-02)

#### Scenario: Signature rule
- **GIVEN** mi–re–do in 12 major keys
- **THEN** sol–fa–mi above, do–la–sol below

### Requirement: First styles
The app SHALL offer Pop + Pentatonic, Pop Solfège and Pentatonic Stack. (E03-REQ-03)

#### Scenario: First styles
- **GIVEN** the style list
- **THEN** three styles with the 0.3.0 levels and pans

### Requirement: Singable range
IF a planned note lies outside C2 to C6, THEN the planner SHALL move that note by an octave. (E03-REQ-11)

#### Scenario: Singable range
- **GIVEN** a lead at E2 with a lower voice
- **THEN** the voice moves up an octave
