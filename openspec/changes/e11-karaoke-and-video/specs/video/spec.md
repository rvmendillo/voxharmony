## ADDED Requirements

### Requirement: Film a part
WHERE the singer turns the camera on, the app SHALL film while it records and keep the picture with the sound. (E11-REQ-08)

#### Scenario: Film a part
- **GIVEN** move, trim, split and copy a filmed clip
- **THEN** the picture stays with the sound

### Requirement: Grid
WHEN the singer makes a video, the app SHALL show every filmed part that is heard, side by side and in time. (E11-REQ-09)

#### Scenario: Grid
- **GIVEN** a red film from the start and a green one after a second
- **THEN** each in its place at its time, with one sound track

### Requirement: Shapes
The app SHALL make videos that are upright, square or wide. (E11-REQ-10)

#### Scenario: Shapes
- **GIVEN** one to nine parts in three shapes
- **THEN** no gap, no overlap, no distortion

### Requirement: Mix as sound
The sound of a video SHALL come from the same mixer as every export. (E11-REQ-11)

#### Scenario: Mix as sound
- **GIVEN** a red film from the start and a green one after a second
- **THEN** each in its place at its time, with one sound track

### Requirement: Words in the video
WHERE a take has timed lyrics, the app SHALL offer to write them into the video. (E11-REQ-12)

#### Scenario: Words in the video
- **GIVEN** a line that begins after half a second
- **THEN** it is on the picture from then on

### Requirement: No camera
IF the camera is refused or stops, THEN the app SHALL say so and keep every recorded sound. (E11-REQ-14)

#### Scenario: No camera
- **GIVEN** a refused camera
- **THEN** an explanation with a way to Settings
