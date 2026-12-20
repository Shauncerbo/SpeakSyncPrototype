# Transcription silence mitigation — Android retest notes

## Confirmed pipeline findings

- `RehearsalAudioRecorder` writes the original PCM16, 16 kHz mono samples once into the final WAV. Live feedback receives 10 seconds of new samples with up to 750 ms of preceding audio. With live feedback disabled the old recording path used AAC. Microphone level and readiness RMS are volume measurements, not voice activity detectors.
- The previous live service submitted every completed chunk, including silent chunks. DeepInfra requested plain JSON at temperature zero, without a forced language or context prompt. Its `transcribeWithWordTimestamps` method returned only text; therefore live overlap handling used text matching rather than actual timestamps.
- Final results originate from one full-recording transcription, not a concatenation of the live responses. A bounded live queue and stop/dispose checks already prevent accumulation or delivery from a stopped service. No evidence was found that the final transcript is built by duplicating live chunks. The reported phrase is consistent with Whisper hallucination on non-speech, but the offending recording and actual response diagnostics were not supplied, so the exact causal mechanism is not proven.

## Corrections and boundaries

- Flat PCM runs (including digital zero and constant DC offset) cannot contain changing speech. Skip a live request if its new audio is entirely flat, even when the carried overlap contains old speech. Entirely flat final WAVs return no-speech instead of sending an API request. An empty capture or prematurely ended recording is a recording error, not intentional silence.
- DeepInfra final-only mode now prefers the same PCM capture as live mode, without buffering or emitting live chunks. AAC remains the fallback if PCM cannot start; local waveform inspection is unavailable for AAC. The Groq final-only configuration retains its compressed recording path and upload limit.
- DeepInfra's public [OpenAPI schema](https://api.deepinfra.com/openapi.json) lists `verbose_json`, the repeated multipart field `timestamp_granularities[]` with `word` and `segment` choices, and `temperature`. It does not expose `no_speech_threshold`, `logprob_threshold`, a VAD option, or `condition_on_previous_text` at this endpoint. See also the [model API documentation](https://deepinfra.com/openai/whisper-large-v3/api). The implementation requests the two timestamp granularities in one request. No provider credentials or actual cloud requests were used for automated tests.
- Use optional confidence fields only when both indicate non-speech: `no_speech_prob > 0.6` and `avg_logprob < -1.0`, based on the [upstream Whisper decoder defaults](https://github.com/openai/whisper/blob/main/whisper/transcribe.py). These are not newly calibrated SpeakSync grading or acoustic thresholds. DeepInfra's schema does not guarantee these fields for the selected model. Reject a timestamped interval if it has reliable flat-signal evidence, or the combined confidence evidence. Do not blacklist phrases. Only rebuild from complete metadata and deduplicate identical timed occurrences; preserve deliberate repetitions at distinct times. The existing text-only partial-overlap fallback remains ambiguous when timestamps are absent.
- No pauses are removed from the original recording and no duration is recalculated from the retained transcript. The final accepted text feeds the existing final word/filler counts, script comparison and scoring. Missing text leaves speech scores unavailable. All existing score policies and stored records are untouched.
- This is conservative silence and response-evidence filtering, **not a calibrated standalone VAD**. Ordinary variable room noise or a high-confidence hallucination may still be accepted when no usable timing/confidence evidence is supplied. No untested RMS cutoff was introduced because it could suppress quiet speech or localized fillers. An independently validated local VAD would require a separate device-calibration and dependency validation exercise if these mitigations prove insufficient. Recognition accuracy, provider runtime response details and device performance are still unverified.

## Android retest checklist

Use the privately configured debug APK. Test independently with Live Feedback ON and OFF. Use a quiet room, then a fan or other background noise; do not use a television containing human speech as a no-speech reference.

1. Remain silent for at least two live chunks and end the rehearsal without speaking. Verify no artificial speech, no speech-dependent score, and the full elapsed rehearsal duration.
2. Remain silent, speak several sentences, pause over one or more chunk boundaries, then resume and end with silence. Verify no unsupported phrase and compare the final transcript against a manually verified reference.
3. Say the phrase reported as hallucinated deliberately, including repetitions. Say quiet short fillers and code-switch between English, Filipino and Cebuano. Verify legitimate phrases and fillers are preserved, including repeats near boundaries.
4. Test microphone interruption, mute, cancellation, restart and network loss. Verify unavailable results and no stale feedback. Confirm saved history is not overwritten.
5. Compare accepted final word count, filler count, WPM and score against the manual transcript and full rehearsal duration. Do not treat fewer hallucinations in one example as scientifically established accuracy improvement.

## Verification (20 December 2026)

- Dart formatting on changed Dart files completed.
- `flutter analyze --no-pub`: no issues found after resolving six informational lint findings.
- `flutter test --no-pub --reporter expanded`: 856 passed, zero failures (13 additional tests relative to the 843-test baseline).
- `flutter build apk --debug --no-pub --dart-define-from-file=.env.json`: successful. Private artifact: `build/app/outputs/flutter-apk/app-debug.apk` (246,581,782 bytes).
- Actual DeepInfra inference and physical Android tests: not executed. The automated transcription tests use synthetic waveforms and mocked HTTP responses, not recognition of real speech.
- No commit or push performed. Existing uncommitted scoring-terminology revision preserved.
