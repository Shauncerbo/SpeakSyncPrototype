import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/app_theme.dart';

const privacyPolicyVersion = '2026-12-24-v1';

/// Shared disclosure so registration and Settings describe the same actual
/// data flows. This is the prototype's privacy notice, not a claim of legal
/// compliance or an independently reviewed production privacy policy.
Future<void> showPrivacyPolicy(
  BuildContext context, {
  bool registration = false,
}) => showDialog<void>(
  context: context,
  animationStyle: dialogMotion(context),
  builder: (dialogContext) => AlertDialog(
    scrollable: true,
    title: Row(
      children: [
        const Icon(Icons.privacy_tip_outlined, color: accentTeal),
        const SizedBox(width: 10),
        Expanded(
          child: Text(registration ? 'Privacy Policy' : 'Privacy Details'),
        ),
      ],
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final point in [
          'Firebase Authentication processes your account information and sign-in credentials. SpeakSync does not store your password in Hive.',
          'Recorded speech audio is sent to ${AppConfig.transcriptionProviderName} for OpenAI Whisper transcription. Optional live feedback also sends short audio chunks.',
          'MediaPipe Pose and Face analyze camera frames locally on your device. The normal rehearsal flow does not save or upload video. Head direction does not measure eye contact or concentration.',
          'Transcripts, reference scripts, rehearsal results, and preferences are stored locally using Hive. If local storage is unavailable, unsaved data stays in app memory. Rehearsal history is not synchronized to the cloud and may be lost if you uninstall the app.',
          'The app attempts to delete temporary audio after processing, restart, or cancellation. Crashes or cleanup errors can leave files behind.',
          '${AppConfig.transcriptionProviderName} handles uploaded audio under its own policies. The app cannot verify provider-side deletion.',
          'Only record speech and provide scripts you have permission to use. You can manage camera and microphone permissions in your device settings and sign out of your account.',
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: successGreen,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    point,
                    style: const TextStyle(fontSize: 13, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          'Version: $privacyPolicyVersion',
          style: TextStyle(color: mutedText, fontSize: 12),
        ),
      ],
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.of(dialogContext).pop(),
        child: const Text('Got it'),
      ),
    ],
  ),
);
