## ADDED Requirements

### Requirement: IPA
WHEN a push passes every check, the pipeline SHALL publish an unsigned IPA. (E01-REQ-12)

#### Scenario: IPA
- **GIVEN** a normal build; a copy with one part removed
- **THEN** IPA published; the check fails and names the part

### Requirement: IPA check
IF the IPA lacks an expected part, THEN the pipeline SHALL fail. (E01-REQ-13)

#### Scenario: IPA check
- **GIVEN** a normal build; a copy with one part removed
- **THEN** IPA published; the check fails and names the part
