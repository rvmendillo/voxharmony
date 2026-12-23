## ADDED Requirements

### Requirement: Tracks
A song SHALL hold at least eight added tracks beside the lead with its harmonies. (E09-REQ-01)

#### Scenario: Tracks
- **GIVEN** eight tracks with their own strips
- **THEN** each is heard with its settings

### Requirement: Add a sound
WHEN the singer imports a file into a song, the app SHALL add a track with that sound at the playhead. (E09-REQ-02)

#### Scenario: Add a sound
- **GIVEN** import at a playhead of 2 s
- **THEN** a clip that starts at 2 s

### Requirement: Move
WHEN the singer drags a clip, the app SHALL move that clip along the timeline. (E09-REQ-03)

#### Scenario: Move
- **GIVEN** drag a clip by 0.6 s at 120 beats per minute
- **THEN** 0.6 s without Snap, 0.5 s with Snap

### Requirement: Snap
WHILE Snap is on, the app SHALL place a moved clip on the nearest beat. (E09-REQ-04)

#### Scenario: Snap
- **GIVEN** drag a clip by 0.6 s at 120 beats per minute
- **THEN** 0.6 s without Snap, 0.5 s with Snap

### Requirement: Trim
WHEN the singer drags an edge of a clip, the app SHALL change where the clip starts or ends. (E09-REQ-05)

#### Scenario: Trim
- **GIVEN** trim 1 s from the start
- **THEN** the rest stays at its time

### Requirement: Split
WHEN the singer splits a clip at the playhead, the app SHALL make two clips that sound like the one before. (E09-REQ-06)

#### Scenario: Split
- **GIVEN** split in the middle of a tone
- **THEN** equal samples before and after

### Requirement: Copy and remove
WHEN the singer duplicates or removes a clip, the app SHALL leave its recording in place. (E09-REQ-07)

#### Scenario: Copy and remove
- **GIVEN** remove the last clip of a recording
- **THEN** the file is still there; Undo brings the clip back

### Requirement: Fades
The app SHALL fade each edge of a clip over the time the singer sets, from 5 ms up. (E09-REQ-08)

#### Scenario: Fades
- **GIVEN** fades of 0 and 200 ms
- **THEN** no click; a straight fade over 200 ms

### Requirement: Undo
WHEN the singer taps Undo, the app SHALL restore the song as it was before the last change. (E09-REQ-09)

#### Scenario: Undo
- **GIVEN** twenty different edits
- **THEN** twenty undos give the first song, twenty redos the last

### Requirement: Track strip
The app SHALL give every track a level, a pan, mute, solo and an effect. (E09-REQ-10)

#### Scenario: Track strip
- **GIVEN** eight tracks with their own strips
- **THEN** each is heard with its settings

### Requirement: Loop
WHILE Loop is on, the app SHALL repeat the chosen bars without a gap. (E09-REQ-11)

#### Scenario: Loop
- **GIVEN** loop two bars
- **THEN** the join is sample-exact

### Requirement: Any voice leads
WHEN the singer chooses a voice track as the lead, the app SHALL make the harmonies from that track. (E09-REQ-12)

#### Scenario: Any voice leads
- **GIVEN** choose the second voice as the lead
- **THEN** its notes are harmonised
