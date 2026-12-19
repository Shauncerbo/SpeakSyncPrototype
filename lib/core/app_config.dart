import '../services/groq_transcription_service.dart';
import '../services/deepinfra_transcription_service.dart';

class AppConfig {
  const AppConfig._();

  static const groqApiKey = String.fromEnvironment('GROQ_API_KEY');
  static const deepInfraApiKey = String.fromEnvironment('DEEPINFRA_API_KEY');
  static const transcriptionProvider = String.fromEnvironment(
    'TRANSCRIPTION_PROVIDER',
    defaultValue: 'deepinfra',
  );
  static bool get usesGroq =>
      transcriptionProvider.trim().toLowerCase() == 'groq';
  static bool get providerSupported =>
      usesGroq || transcriptionProvider.trim().toLowerCase() == 'deepinfra';
  static bool get hasTranscriptionKey =>
      providerSupported &&
      (usesGroq
          ? groqApiKey.trim().isNotEmpty
          : deepInfraApiKey.trim().isNotEmpty);
  static String get transcriptionProviderName =>
      usesGroq ? 'Groq' : 'DeepInfra';
  static GroqTranscriptionService createTranscriber({required bool live}) {
    if (usesGroq) {
      return live
          ? GroqTranscriptionService.liveFeedback(
              apiKey: groqApiKey,
              enableContextPrompt: transcriptionContextEnabled,
            )
          : GroqTranscriptionService.finalRecording(
              apiKey: groqApiKey,
              model: finalTranscriptionModel,
              enableContextPrompt: transcriptionContextEnabled,
            );
    }
    return DeepInfraTranscriptionService(
      apiKey: providerSupported ? deepInfraApiKey : '',
      requestTimeout: live
          ? const Duration(seconds: 8)
          : const Duration(seconds: 90),
      maxRetries: live ? 0 : 1,
    );
  }

  static const _finalTranscriptionModel = String.fromEnvironment(
    'GROQ_FINAL_TRANSCRIPTION_MODEL',
    defaultValue: 'whisper-large-v3',
  );

  static GroqWhisperModel get finalTranscriptionModel =>
      GroqWhisperModel.fromApiName(_finalTranscriptionModel);

  static const transcriptionContextEnabled = bool.fromEnvironment(
    'GROQ_TRANSCRIPTION_CONTEXT_ENABLED',
    defaultValue: true,
  );

  static bool get hasGroqApiKey => groqApiKey.trim().isNotEmpty;
}
