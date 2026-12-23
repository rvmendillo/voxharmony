## ADDED Requirements

### Requirement: Voice strip
WHILE the take plays, the app SHALL apply level, pan, mute and solo changes within 100 ms. (E03-REQ-13)

#### Scenario: Voice strip
- **GIVEN** move a level while blocks are pulled
- **THEN** the change is in the next block, without a click

### Requirement: Heard is exported
WHEN the singer exports a mix, the app SHALL write the samples that the preview plays. (E03-REQ-14)

#### Scenario: Heard is exported
- **GIVEN** preview blocks of any size against one export
- **THEN** equal samples

### Requirement: Formats
The app SHALL export a mix as M4A or as WAV. (E03-REQ-15)

#### Scenario: Formats
- **GIVEN** export M4A and WAV
- **THEN** both open again with the right length and pitch

### Requirement: Stems
WHEN the singer exports stems, the app SHALL write one WAV file for the lead and for each voice. (E03-REQ-16)

#### Scenario: Stems
- **GIVEN** a style with two voices
- **THEN** three WAV files that add up to the mix before the limiter

### Requirement: Level
The mixer SHALL keep every output sample at or below −1 dBFS. (E03-REQ-17)

#### Scenario: Level
- **GIVEN** every voice at full level
- **THEN** peak at or below −1 dBFS

### Requirement: No space
IF an export cannot be written, THEN the app SHALL remove the partial file before naming the cause. (E03-REQ-18)

#### Scenario: No space
- **GIVEN** a folder that cannot be written
- **THEN** no partial file, the message from EXPERIENCE.md
