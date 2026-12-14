# Phase 5A physical-device testing checklist

This is a preparation document, not a record of completed device tests. Test
only with consented participants and approved test accounts. Avoid capturing
names, emails, credentials, API keys, reference scripts, transcripts, or audio
in screenshots and recordings unless explicitly consented and necessary.
Store evidence privately according to the research protocol; use participant
codes and redact sensitive content. Record phone model, Android version, app
build ID, date, network conditions, and tester initials separately.

For a development run from the project root, install Flutter/Android tooling,
connect an authorized Android phone, and use:

```powershell
flutter pub get
flutter devices
flutter run -d <device-id> --dart-define-from-file=.env.json
```

The local `.env.json` must be provisioned privately and must not be committed or
shared in screenshots. A client-embedded key remains extractable even when it
comes from a define file; this is not a production security solution. Do not
perform these steps without the project's authorization. API requests may use
quota or incur costs. This document does not authorize actual testing or builds.

For every case, enter actual result, Pass/Fail, evidence reference, and remarks.
Use synthetic or consented data. The numerical example below is a controlled
comparison target, not an expected recognition result for unverified speech.

| ID | Feature | Setup | Exact actions | Expected result | Actual result | Pass/Fail | Evidence | Remarks |
|---|---|---|---|---|---|---|---|---|
| A-01 | Startup | Authorized Android development install | Launch app; open About. | App opens; About shows Phase 4D.3 and build ID. | — | — | Redacted About screenshot | — |
| B-01 | Accounts | Two consented verified test accounts, network available | Register/verify, sign in as A, sign out, sign in as B, reopen an old A screen if possible. | Verification is required; B cannot view A's reports. | — | — | Redacted account-flow screenshots | — |
| C-01 | Navigation | Signed-in account | Navigate Home, Progress, Settings, then back. | Screens load without overflow; selected tab is correct. | — | — | Screen recording without personal data | — |
| D-01 | Scripts/documents | Text-based PDF, DOCX, TXT, image-only PDF and typed sample | Select Prepared and Persuasive; enter text; upload each file; try scanned PDF. | Supported text extracts; scanned/image-only PDF shows clear unsupported message. | — | — | Redacted setup/error screenshots | — |
| E-01 | Readiness | Camera/mic permissions initially denied | Open device check; deny each permission; follow Retry/instructions, then allow. | Unavailable device is identified; start remains blocked until required devices work. | — | — | Permission and retry screenshots | — |
| F-01 | Prepared | Consented typed or uploaded script | Complete Prepared rehearsal and save report. | Final transcript, script comparison, available scores and coaching appear. | — | — | Redacted report screenshots | — |
| G-01 | Persuasive | Consented reference script | Complete Persuasive rehearsal and view comparison. | Script remains linked; omissions/additions are wording feedback, not factual grading. | — | — | Redacted report screenshot | — |
| H-01 | Impromptu | Topic with no script | Select Impromptu, rehearse, finish and save. | No script required or inappropriate comparison shown. | — | — | Setup/report screenshots | — |
| I-01 | Live feedback | Two rehearsals, same network | Run once with Live Feedback on, once off. | On uses near-real-time chunk feedback; off sends no live chunks; final transcription remains separate. | — | — | Redacted screen recording | Check network/API logs only with authorization. |
| J-01 | Pace/fillers | Consented recording and manually verified transcript | Rehearse, check final transcript, count recognized words and listed filler occurrences, divide by elapsed minutes. | Displayed WPM/FPM and provisional scores match final recognized text and duration. | — | — | Redacted calculations and report | Whisper may omit words. |
| K-01 | Pose/face | Stable phone, varied lighting and viewpoints | Rehearse facing/turning away and changing upper-body posture; inspect valid-time coverage. | Only valid samples contribute; missing landmarks are unavailable, not automatically poor. | — | — | Consented positioning video and redacted report | Camera direction is not eye contact. |
| L-01 | Overall score | All monitors enabled with valid speech and visual coverage | Compare four unrounded components and 25/30/25/20 weights with report. | Overall agrees within display rounding; no overall score if any required component is unavailable. | — | — | Redacted calculation/report | Provisional, not academically validated. |
| M-01 | Report/coaching | Completed rehearsal | Compare transcript, counts, coaching, script feedback and visual coverage on completed report and reopened details. | Values agree; coaching uses available measurements; no factual correctness claim. | — | — | Redacted paired screenshots | — |
| N-01 | Persistence | Signed-in test account and functioning local storage | Save once, close app fully, reopen and inspect same report. | Report, policies and evidence reopen without duplicate; result remains account-specific. | — | — | Redacted before/after screenshots | — |
| O-01 | Ranking | At least two eligible attempts, same topic/type | Save repeated rehearsals, open topic ranking; inspect chronology; add another attempt. | Rank uses unrounded scores; Best Attempt only with two eligible; chronology is separate. | — | — | Redacted ranking screenshots | Different scripts/conditions affect comparability. |
| P-01 | Disabled monitors | Run with each required monitoring setting off separately | Finish and inspect report. | Disabled component and Overall Score are unavailable, not zero; other measured components remain visible. | — | — | Redacted screenshots for each setting | — |
| Q-01 | Network failure | Approved controlled offline test | Disable Wi-Fi/data at readiness and during/after recording; restore it. | Clear connectivity/transcription status; no fabricated score or rank. | — | — | Redacted error screenshots | No real API request when offline. |
| R-01 | Silence/interruptions | Quiet environment; then separate muted/backgrounded run | Rehearse silently; in another run mute/unmute or background/resume, then finish. | No recognized speech gives unavailable scores; muted/backgrounded capture is flagged and cannot be ranked. | — | — | Redacted report/status screenshots | Other OS interruptions need investigation. |
| S-01 | Settings/About | Authenticated user | Change preferences, restart, reopen settings and About. | Persisted choices reload; policy/build labels are accurate. | — | — | Redacted settings/About screenshots | — |
| T-01 | Historical data | Backed-up consented legacy test data | Open old report without overwriting; compare topic history. | Old records remain readable; absent policy/evidence is not invented or rescored. | — | — | Redacted old-record screenshot | Never downgrade production data without a backup. |

Record any unexpected crash, heat, dropped frame, camera/mic interruption,
incorrect transcript, mismatch between actual audio duration and rehearsal
duration, or cleanup failure. A pass in this checklist is not academic
validation or a production-security assessment.
