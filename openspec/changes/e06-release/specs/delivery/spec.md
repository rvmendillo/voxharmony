## ADDED Requirements

### Requirement: Release
WHEN a push raises the app version, the pipeline SHALL publish a release with the IPA of that version. (E06-REQ-07)

#### Scenario: Release
- **GIVEN** a push with version 1.0.0
- **THEN** a release with the IPA
