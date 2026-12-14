# SpeakSync Data Dictionary

## 1. Overview

SpeakSync uses Hive for local persistence. Hive boxes act as collections, and
their keys act as primary keys. Relationships are stored as string IDs and are
validated by `HiveRepository` because Hive does not enforce foreign keys.

**Legend**

- **PK:** Primary key and Hive record key
- **LR:** Logical reference to another record
- **Required:** Must be provided before saving
- **Optional:** May be null

## 2. Hive Box Inventory

| Box | Model | Key | Status |
|---|---|---|---|
| `users` | `User` | `userId` | Implemented |
| `appPreferences` | `AppPreferences` | `userId` | Implemented |
| `speechProfiles` | `SpeechProfile` | `speechProfileId` | Implemented |
| `rehearsalSessions` | `RehearsalSession` | `sessionId` | Implemented |
| `fillerWordLogs` | `FillerWordLog` | `logId` | Implemented |
| `performanceReports` | `PerformanceReport` | `reportId` | Implemented |
| `applicationMetadata` | Dynamic metadata | Metadata key | Implemented |

The metadata box stores one-time flags for demo-data seeding and legacy-user
migration.

## 3. User

**Box:** `users`  
**Hive type ID:** `0`

| Field | Type | Key/reference | Requirement |
|---|---|---|---|
| `userId` | String | PK | Required |
| `firstName` | String | - | Required |
| `middleName` | String | - | Optional |
| `lastName` | String | - | Required |
| `email` | String | Unique by application rule | Required |
| `schoolName` | String | - | Optional |
| `createdAt` | DateTime | - | Required |

No password field is stored in this model. The previous Hive password field was
removed, and legacy profiles are migrated without it.

## 4. AppPreferences

**Box:** `appPreferences`  
**Hive type ID:** `1`

| Field | Type | Key/reference | Requirement |
|---|---|---|---|
| `userId` | String | PK and LR to `users.userId` | Required |
| `defaultLanguage` | String | - | Required |
| `defaultDuration` | String | - | Required |
| `liveFeedback` | Boolean | - | Required |
| `bodyMonitoring` | Boolean | - | Required |
| `cameraAttentionMonitoring` | Boolean | - | Required |
| `fillerMonitoring` | Boolean | - | Required |
| `paceMonitoring` | Boolean | - | Required |
| `alertFrequency` | String | - | Required |

## 5. SpeechProfile

**Box:** `speechProfiles`  
**Hive type ID:** `2`

| Field | Type | Key/reference | Requirement |
|---|---|---|---|
| `speechProfileId` | String | PK | Required |
| `userId` | String | LR to `users.userId` | Required |
| `speechTitle` | String | - | Required |
| `speechType` | String | - | Required |
| `languageMode` | String | - | Required |
| `targetDurationSeconds` | Integer | - | Required, non-negative |
| `speechContent` | String | - | Optional |
| `createdAt` | DateTime | - | Required |
| `updatedAt` | DateTime | - | Required |

## 6. RehearsalSession

**Box:** `rehearsalSessions`  
**Hive type ID:** `3`

This model stores rehearsal metadata and monitoring choices. Scores and
feedback are stored separately in `PerformanceReport`.

| Field | Type | Key/reference | Requirement |
|---|---|---|---|
| `sessionId` | String | PK | Required |
| `userId` | String | LR to `users.userId` | Required |
| `speechProfileId` | String | LR to `speechProfiles.speechProfileId` | Required |
| `speechTitle` | String | - | Required |
| `speechType` | String | - | Required |
| `languageMode` | String | - | Required |
| `targetDurationSeconds` | Integer | - | Required, non-negative |
| `durationSeconds` | Integer | - | Required, non-negative |
| `sessionDate` | DateTime | - | Required |
| `liveAlertsEnabled` | Boolean | - | Required |
| `bodyLanguageEnabled` | Boolean | - | Required |
| `fillerWordEnabled` | Boolean | - | Required |
| `speakingPaceEnabled` | Boolean | - | Required |
| `cameraAttentionEnabled` | Boolean | - | Required |

## 7. FillerWordLog

**Box:** `fillerWordLogs`  
**Hive type ID:** `4`

| Field | Type | Key/reference | Requirement |
|---|---|---|---|
| `logId` | String | PK | Required |
| `sessionId` | String | LR to `rehearsalSessions.sessionId` | Required |
| `fillerWord` | String | - | Required |
| `occurrenceCount` | Integer | - | Required, non-negative |
| `detectedTimes` | List<Integer> | - | Required, non-negative values |

`occurrenceCount` must equal `detectedTimes.length`. Detection times are
prototype-generated until real speech processing is implemented.

## 8. PerformanceReport

**Box:** `performanceReports`  
**Hive type ID:** `5`

| Field | Type | Key/reference | Requirement |
|---|---|---|---|
| `reportId` | String | PK | Required |
| `sessionId` | String | LR to `rehearsalSessions.sessionId` | Required and unique per session |
| `totalWords` | Integer | - | Required, non-negative |
| `wordsPerMinute` | Double? | - | Actual final-transcript WPM, null when unavailable |
| `paceScore` | Integer? | - | Null in new reports: scoring policy not implemented |
| `fillerScore` | Integer? | - | Hive field 5: legacy score; null on new reports and never treated as the Phase 4C score |
| `goodPostureSeconds` | Integer? | - | Genuine acceptable-pose time, otherwise null |
| `postureScore` | Integer? | - | Rounded acceptable-time percentage, only with sufficient valid coverage; not a validated educational score |
| `cameraFacingSeconds` | Integer? | - | Genuine head-facing time, otherwise null |
| `cameraScore` | Integer? | - | Rounded estimated head-facing percentage, only with sufficient valid coverage; not eye contact |
| `overallScore` | Integer? | - | Hive field 10: legacy integer, null in new reports; never treated as the Phase 4D.1 score |
| `coachingTips` | List<String> | - | Final measurement-based advice; legacy tips are not trusted by the UI |
| `textTranscript` | String | - | Optional |
| `createdAt` | DateTime | - | Required |
| `fillerCounts` | Map<String, Integer> | - | Required |
| `recommendedPosture` | String | - | Derived posture advice/unavailability on new saves; legacy fixed text is not displayed |
| `isPrototypeData` | Boolean | - | Required |
| `validPostureSeconds` | Integer? | - | Hive field 25: valid Pose coverage; null for legacy records |
| `validFaceAnalysisMilliseconds` | Integer? | - | Hive field 26: valid Face coverage; null for legacy records |
| `cameraFramingMilliseconds` | Map<String, Integer>? | - | Optional Hive field 27: valid milliseconds classified tooClose, proper, tooFar; unavailable intervals excluded |
| `proportionalPaceScore` | double? | - | Hive field 28: provisional P1 score, nullable |
| `paceScoringPolicyId` | String? | - | Hive field 29: policy identifier for the stored P1 score; null for older records |
| `numericalFillerScore` | double? | - | Hive field 30: provisional final-transcript bounded-linear filler score; null when unavailable |
| `fillerScoringPolicyId` | String? | - | Hive field 31: `phase4c.filler-bounded-linear-v1` for the stored score; null for older records |
| `numericalOverallScore` | double? | - | Hive field 32: unrounded provisional weighted score when all components are available |
| `overallScoringPolicyId` | String? | - | Hive field 33: `phase4d1.overall-weighted-v1` when a compatible score is saved |
| `postureAcceptableMicroseconds` | int? | - | Hive field 34: tracked acceptable-pose time in microseconds |
| `postureValidMicroseconds` | int? | - | Hive field 35: tracked valid-pose analysis time in microseconds |
| `cameraFacingMicroseconds` | int? | - | Hive field 36: tracked camera-facing time in microseconds |
| `cameraValidMicroseconds` | int? | - | Hive field 37: tracked valid face-analysis time in microseconds |
| `speechAudioIncomplete` | bool? | - | Hive field 38: true when the microphone was muted or the app backgrounded during active rehearsal; null on older reports where capture completeness is unknown |

Existing field indexes 0–37 and type ID 5 are unchanged. Field 38 is optional.
New reports marked incomplete retain their partial transcript but have no speech
or overall scores. Old null markers do not prove the earlier recording was complete;
previously stored scores remain visible, but those attempts are excluded from ranking.
Old records are not rewritten or silently rescored; old apps may
ignore or discard new fields when rewriting a report, so downgrades are unsafe.
See [Phase 4B.3](phase_4b3_pace_policy.md). Saved monitoring choices remain in `RehearsalSession` and are restored
to the runtime `PracticeSession`; they gate advice and measured-result displays.
See [Phase 4A](phase_4a_measurement_coaching.md) for availability and compatibility.
See [Phase 4D.1](phase_4d1_overall_policy.md) for precise visual evidence and overall scoring provenance.

## 9. Temporary PracticeSettings

**Storage:** In-memory application state

This model remains temporary between Practice Setup and the completed
rehearsal:

| Field | Type |
|---|---|
| `speechTitle` | String |
| `speechType` | String |
| `languageMode` | String |
| `selectedDuration` | String |
| `monitorBodyLanguage` | Boolean |
| `monitorCameraAttention` | Boolean |
| `monitorFillers` | Boolean |
| `monitorPace` | Boolean |
| `enableLiveFeedback` | Boolean |

When a completed report is saved, these choices are mapped into a
`SpeechProfile` and `RehearsalSession`.

## 10. UI Aggregate: PracticeSession

`PracticeSession` remains the non-Hive view model used by the current Home,
Progress, Ranking, Report, and Session Details screens. It is reconstructed by
joining:

```text
RehearsalSession + PerformanceReport -> PracticeSession
```

Filler detail is available separately through `FillerWordLog`. Keeping this
aggregate prevents a destructive rewrite of the existing interface.

## 11. Relationships

```text
User
 |-- one AppPreferences
 |-- many SpeechProfiles
 `-- many RehearsalSessions
          |-- one PerformanceReport
          `-- many FillerWordLogs
```

| Parent | Child | Relationship |
|---|---|---|
| User | AppPreferences | One-to-one |
| User | SpeechProfile | One-to-many |
| User | RehearsalSession | One-to-many |
| SpeechProfile | RehearsalSession | One-to-many |
| RehearsalSession | PerformanceReport | One-to-one |
| RehearsalSession | FillerWordLog | One-to-many |

## 12. Integrity Rules

The repository applies these rules:

1. Record IDs cannot be empty and are used as unique Hive keys.
2. Durations, word counts, and detection times cannot be negative.
3. Scores must remain between 0 and 100.
4. A filler log must reference an existing rehearsal session.
5. A filler log's count must equal the number of detection times.
6. A performance report must reference an existing rehearsal session.
7. A rehearsal session can have no more than one performance report.
8. Duplicate saves of the same completed report are rejected.
9. Deleting a session also deletes its report and filler logs.
10. An unused speech profile is removed after its final session is deleted.
11. Prototype results set `isPrototypeData` to `true`.
12. Plain-text passwords are never written to Hive.
13. Email addresses are normalized and must be unique between users.
14. Preferences and speech profiles must reference an existing user.
15. Rehearsal sessions must reference an existing speech profile owned by the
    same user.

## 13. Demo Data Seeding

The four demonstration sessions are inserted only when the rehearsal and
report boxes are empty. The `applicationMetadata` box stores a versioned flag
after successful seeding so reopening the app does not duplicate them.

Clearing prototype data removes the related sessions, reports, logs, and
unused speech profiles. The metadata flag remains set, so cleared demo data is
not automatically restored on the next launch.
