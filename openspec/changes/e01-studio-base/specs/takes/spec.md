## ADDED Requirements

### Requirement: Record
WHEN the singer taps Record, the app SHALL record the microphone into a new take. (E01-REQ-01)

#### Scenario: Record
- **GIVEN** a recorder that delivers a known tone
- **THEN** a take with that tone and its length

### Requirement: Import
WHEN the singer picks an audio or video file, the app SHALL copy its sound into a new take. (E01-REQ-02)

#### Scenario: Import
- **GIVEN** WAV, M4A and MP4 files with a known tone
- **THEN** a take with the same length and pitch

#### Scenario: Local copy
- **GIVEN** a file that another app or iCloud holds
- **THEN** the app reads a copy of its own, removes that copy afterwards, and leaves the original alone

### Requirement: Play
WHEN the singer taps Play, the app SHALL play the open take from the playhead. (E01-REQ-03)

#### Scenario: Play
- **GIVEN** a take, playhead at 1 s
- **THEN** playback starts at 1 s and stops at the end

### Requirement: List
The app SHALL list every take with its name, date and length, newest first. (E01-REQ-04)

#### Scenario: List
- **GIVEN** three takes, one renamed, library opened again
- **THEN** newest first, new name kept

### Requirement: Rename
WHEN the singer renames a take, the app SHALL keep the new name after a restart. (E01-REQ-05)

#### Scenario: Rename
- **GIVEN** three takes, one renamed, library opened again
- **THEN** newest first, new name kept

### Requirement: Delete
WHEN the singer confirms a delete, the app SHALL remove the take with every file made from it. (E01-REQ-06)

#### Scenario: Delete
- **GIVEN** delete one of two takes
- **THEN** its folder is gone, the other is untouched

### Requirement: Old recordings
WHEN the app opens, the app SHALL list the recordings that version 0.3.0 left on the device. (E01-REQ-07)

#### Scenario: Old recordings
- **GIVEN** a folder with `Vocal-*.m4a`, `Imported-*` and `VoxHarmony-*.m4a`
- **THEN** the first two are listed, the third is not, no file moved

### Requirement: Microphone refused
IF microphone access is refused, THEN the app SHALL offer a button that opens Settings. (E01-REQ-08)

#### Scenario: Microphone refused
- **GIVEN** permission refused
- **THEN** message with Open Settings; Import works

### Requirement: Unreadable file
IF a picked file holds no readable sound, THEN the app SHALL say so without adding a take. (E01-REQ-09)

#### Scenario: Unreadable file
- **GIVEN** a text file named `.m4a`
- **THEN** the message from EXPERIENCE.md; no new take

#### Scenario: File that cannot be opened
- **GIVEN** a file that is missing or that the system refuses
- **THEN** a message with the reason of the system; no new take

### Requirement: Interrupted recording
IF a call or another app interrupts a recording, THEN the app SHALL keep the recorded sound as a take. (E01-REQ-10)

#### Scenario: Interrupted recording
- **GIVEN** a call; a recorder that the system ends by force
- **THEN** a take with the sound so far, and a message

### Requirement: Brand
The first screen SHALL show the VoxHarmony Studio mark, its name and the signature "by Rey". (E01-REQ-11)

#### Scenario: Brand
- **GIVEN** first launch
- **THEN** mark, name and signature are on the screen

### Requirement: Longest take
WHEN a recording reaches 10 minutes, the app SHALL stop the recording and keep the take. (E01-REQ-14)

#### Scenario: Longest take
- **GIVEN** a limit of 2 s and a longer recording; a limit of 1 s and a longer file
- **THEN** the take is kept; the file is refused with a reason

### Requirement: Too long
IF a picked file is longer than 10 minutes, THEN the app SHALL say so without adding a take. (E01-REQ-15)

#### Scenario: Too long
- **GIVEN** a limit of 2 s and a longer recording; a limit of 1 s and a longer file
- **THEN** the take is kept; the file is refused with a reason
