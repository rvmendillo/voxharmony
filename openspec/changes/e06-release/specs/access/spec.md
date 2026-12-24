## ADDED Requirements

### Requirement: Wide screens
WHILE the window is at least 700 points wide, the app SHALL show the takes beside the Studio. (E06-REQ-01)

#### Scenario: Wide screens
- **GIVEN** iPhone and iPad, both orientations
- **THEN** two columns where there is room

### Requirement: Landscape
WHILE an iPhone is in landscape, the Studio SHALL show the note view beside the controls. (E06-REQ-02)

#### Scenario: Landscape
- **GIVEN** iPhone and iPad, both orientations
- **THEN** two columns where there is room

### Requirement: VoiceOver
The app SHALL give every control a spoken name with its value. (E06-REQ-03)

#### Scenario: VoiceOver
- **GIVEN** every screen
- **THEN** no unnamed control

### Requirement: Large text
WHILE the largest text size is set, the app SHALL show every label in full. (E06-REQ-04)

#### Scenario: Large text
- **GIVEN** largest accessibility text size
- **THEN** no cut label

### Requirement: About
The About screen SHALL show the version, the privacy promise and every licence. (E06-REQ-05)

#### Scenario: About
- **GIVEN** about and guide in flight mode
- **THEN** version, promise, licences and guide shown

### Requirement: Guide
The app SHALL show its user guide without a network connection. (E06-REQ-06)

#### Scenario: Guide
- **GIVEN** about and guide in flight mode
- **THEN** version, promise, licences and guide shown
