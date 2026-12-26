import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app.dart';
import '../core/app_config.dart';
import '../core/app_theme.dart';
import '../models/practice_session.dart';
import '../models/practice_settings.dart';
import '../services/groq_transcription_service.dart';
import '../services/filler_analysis.dart';
import '../services/live_filler_feedback_service.dart';
import '../services/internet_connectivity_service.dart';
import '../services/rehearsal_audio_recorder.dart';
import '../services/screen_awake_service.dart';
import '../services/ambient_noise_service.dart';
import '../services/camera_framing.dart';
import '../services/camera_framing_warning_controller.dart';
import '../services/camera_framing_summary.dart';
import '../widgets/live_feedback_overlay.dart';
import '../widgets/performance_scoring_panel.dart';
import '../widgets/coaching_tips_panel.dart';
import '../widgets/rehearsal_report_widgets.dart';
import '../services/posture_analysis.dart';
import '../services/face_attention.dart';
import '../services/posture_landmarker_service.dart';
import '../services/posture_performance.dart';
import '../services/posture_warning_controller.dart';
import '../services/performance_scoring.dart';
import '../services/script_comparison_service.dart';
import '../services/speech_document_service.dart';
import '../services/speaking_pace.dart';
import '../services/speech_transcript.dart';
import '../services/topic_attempt_tracking.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/speaking_pace_card.dart';
import '../widgets/filler_frequency_card.dart';
import '../widgets/practice_step_indicator.dart';
import 'main_shell.dart';

Route<void> _practiceReadinessRoute(
  BuildContext context,
  WidgetBuilder builder,
) {
  if (!MediaQuery.disableAnimationsOf(context)) {
    return MaterialPageRoute<void>(builder: builder);
  }
  return PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, _, _) => builder(context),
  );
}

class PracticeSetupScreen extends StatefulWidget {
  const PracticeSetupScreen({super.key, this.initialSession});

  /// A saved rehearsal used only to prefill a new, separate attempt.
  /// The existing session is never edited or overwritten.
  final PracticeSession? initialSession;

  @override
  State<PracticeSetupScreen> createState() => _PracticeSetupScreenState();
}

class _PracticeSetupScreenState extends State<PracticeSetupScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _speechContentController = TextEditingController();
  final _stepScroll = ScrollController();
  late final AnimationController _stepAnimation;
  int _step = 1;
  bool _openingReadiness = false;
  String? _speechType;
  String? _duration;
  bool _body = true;
  bool _cameraAttention = true;
  bool _fillers = true;
  bool _pace = true;
  bool _live = true;
  bool _loadedPreferences = false;
  bool _isExtractingDocument = false;
  String? _referenceDocumentName;
  final _documentService = const SpeechDocumentService();

  static const _speechTypes = ['Prepared', 'Persuasive', 'Impromptu'];
  static const _durations = [
    '1 minute',
    '3 minutes',
    '5 minutes',
    '10 minutes',
    '15 minutes',
  ];

  @override
  void initState() {
    super.initState();
    _stepAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 170),
      value: 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadedPreferences) return;
    final preferences = AppStateScope.of(context, listen: false).preferences;
    _body = preferences.bodyMonitoring;
    _cameraAttention = preferences.cameraAttentionMonitoring;
    _fillers = preferences.fillerMonitoring;
    _pace = preferences.paceMonitoring;
    _live = preferences.liveFeedback;
    final initialSession = widget.initialSession;
    if (initialSession != null) {
      _titleController.text = initialSession.title;
      if (_speechTypes.contains(initialSession.speechType)) {
        _speechType = initialSession.speechType;
      }
      if (initialSession.speechType == 'Prepared' ||
          initialSession.speechType == 'Persuasive') {
        _speechContentController.text = initialSession.referenceScript ?? '';
        _referenceDocumentName = initialSession.referenceDocumentName;
      }
    }
    _loadedPreferences = true;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _speechContentController.dispose();
    _stepScroll.dispose();
    _stepAnimation.dispose();
    super.dispose();
  }

  void _showStep(int step) {
    FocusScope.of(context).unfocus();
    if (_stepScroll.hasClients) _stepScroll.jumpTo(0);
    setState(() => _step = step);
    if (MediaQuery.disableAnimationsOf(context)) {
      _stepAnimation.value = 1;
    } else {
      _stepAnimation.forward(from: 0);
    }
  }

  String? _validateSpeechTitle(String? value) {
    final title = value?.trim() ?? '';
    if (title.isEmpty) return 'Please enter a speech title.';

    final state = AppStateScope.of(context, listen: false);
    final owner = state.activeUserId;
    if (owner == null) return null;
    // Use the same normalization as topic grouping, without including type
    // when checking whether a new topic title has already been used.
    final titleKey = TopicAttemptTracking.topicKey(title, '');
    final matches = state.topicHistory.where(
      (session) =>
          session.ownerUserId == owner &&
          TopicAttemptTracking.topicKey(session.title, '') == titleKey,
    );
    if (matches.isEmpty) return null;

    // An explicit repeat of an existing topic is an attempt, not a new topic.
    // Editing its title or speech type must not bypass duplicate validation.
    final original = widget.initialSession;
    if (original != null &&
        original.ownerUserId == owner &&
        matches.any((session) => session.id == original.id) &&
        TopicAttemptTracking.topicKey(original.title, original.speechType) ==
            TopicAttemptTracking.topicKey(title, _speechType ?? '')) {
      return null;
    }
    return 'Topic title already used. Open Rehearsals and choose Practice This Topic Again.';
  }

  void _continueDetails() {
    if (_isExtractingDocument) return;
    final errors = _formKey.currentState!.validateGranularly();
    if (errors.isNotEmpty) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _step != 1 || !errors.first.mounted) return;
        Scrollable.ensureVisible(
          errors.first.context,
          alignment: .15,
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 180),
        );
      });
      return;
    }
    _showStep(2);
  }

  Future<void> _continueMonitoring() async {
    if (_openingReadiness) return;
    if (_validateSpeechTitle(_titleController.text) != null) {
      _showStep(1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _step == 1) _formKey.currentState?.validate();
      });
      return;
    }
    final settings = PracticeSettings(
      speechTitle: _titleController.text.trim(),
      speechContent: _speechContentController.text.trim().isEmpty
          ? null
          : _speechContentController.text.trim(),
      referenceDocumentName: _referenceDocumentName,
      speechType: _speechType!,
      // Preserve the existing Hive field as recognition configuration, not
      // as a claim that the actual spoken language was identified as English.
      languageMode: 'Automatic',
      selectedDuration: _duration!,
      monitorBodyLanguage: _body,
      monitorCameraAttention: _cameraAttention,
      monitorFillers: _fillers,
      monitorPace: _pace,
      enableLiveFeedback: _live,
    );
    AppStateScope.of(context, listen: false).setCurrentSetup(settings);
    setState(() => _openingReadiness = true);
    try {
      await Navigator.of(context).push(
        _practiceReadinessRoute(context, (_) => const DeviceCheckScreen()),
      );
    } finally {
      if (mounted) setState(() => _openingReadiness = false);
    }
  }

  bool get _requiresReferenceScript =>
      _speechType == 'Prepared' || _speechType == 'Persuasive';

  bool get _isRepeatAttempt => widget.initialSession != null;

  void _selectSpeechType(String value) {
    setState(() {
      _speechType = value;
      if (value == 'Impromptu') {
        _referenceDocumentName = null;
        _speechContentController.clear();
      }
    });
  }

  Future<void> _chooseSpeechDocument() async {
    if (_isExtractingDocument) return;
    setState(() => _isExtractingDocument = true);
    try {
      final document = await _documentService.pickAndExtract();
      if (document == null || !mounted || !_requiresReferenceScript) return;
      setState(() {
        _referenceDocumentName = document.fileName;
        _speechContentController.text = document.text;
      });
      _formKey.currentState?.validate();
    } on SpeechDocumentException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message), backgroundColor: errorRed),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open the selected speech document.'),
          backgroundColor: errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExtractingDocument = false);
    }
  }

  void _removeSpeechDocument() {
    setState(() {
      _referenceDocumentName = null;
      _speechContentController.clear();
    });
    _formKey.currentState?.validate();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == 2 && !_openingReadiness) _showStep(1);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Practice Setup')),
        body: SafeArea(
          child: SingleChildScrollView(
            controller: _stepScroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: PageFrame(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PracticeStepIndicator(step: _step),
                  const SizedBox(height: 24),
                  FadeTransition(
                    opacity: Tween<double>(
                      begin: .85,
                      end: 1,
                    ).animate(_stepAnimation),
                    child: _step == 1
                        ? _speechDetails(context)
                        : _monitoringPreferences(context),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('setup_back'),
                          onPressed: _openingReadiness
                              ? null
                              : () {
                                  if (_step == 2) {
                                    _showStep(1);
                                  } else {
                                    Navigator.of(context).maybePop();
                                  }
                                },
                          child: const Text('Back'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          key: Key(
                            _step == 1
                                ? 'setup_details_continue'
                                : 'setup_continue',
                          ),
                          onPressed: _isExtractingDocument || _openingReadiness
                              ? null
                              : _step == 1
                              ? _continueDetails
                              : _continueMonitoring,
                          child: const Text('Continue'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _speechDetails(BuildContext context) => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Speech Details',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        Text(
          _isRepeatAttempt
              ? 'Your original speech details are locked. Choose the target duration for this attempt.'
              : 'Prepared and Persuasive speeches require a reference script. Impromptu needs no script.',
          style: const TextStyle(color: mutedText),
        ),
        const SizedBox(height: 20),
        TextFormField(
          key: const Key('speech_title'),
          controller: _titleController,
          readOnly: _isRepeatAttempt,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: const InputDecoration(
            labelText: 'Speech title',
            hintText: 'e.g. Environmental Awareness Speech',
            prefixIcon: Icon(Icons.title_rounded),
            errorMaxLines: 5,
          ),
          validator: _validateSpeechTitle,
        ),
        const SizedBox(height: 16),
        _DropdownField(
          key: const Key('speech_type'),
          label: 'Speech type',
          hint: 'Select speech type',
          icon: Icons.category_outlined,
          value: _speechType,
          items: _speechTypes,
          readOnly: _isRepeatAttempt,
          onChanged: _selectSpeechType,
        ),
        if (_requiresReferenceScript) ...[
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reference script',
                    style: TextStyle(
                      color: navy,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _isRepeatAttempt
                        ? 'The saved reference script will be used for this attempt.'
                        : 'Upload a prepared document, or type or paste the script you will rehearse below.',
                    style: const TextStyle(
                      color: Color(0xFF617085),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_referenceDocumentName == null && !_isRepeatAttempt)
                    OutlinedButton.icon(
                      key: const Key('choose_speech_document'),
                      onPressed: _isExtractingDocument
                          ? null
                          : _chooseSpeechDocument,
                      icon:
                          _isExtractingDocument &&
                              !MediaQuery.disableAnimationsOf(context)
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file_rounded),
                      label: Text(
                        _isExtractingDocument
                            ? 'Reading document...'
                            : 'Choose PDF, DOCX, or TXT',
                      ),
                    )
                  else if (_referenceDocumentName != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: accentTeal.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: accentTeal.withValues(alpha: .25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.description_outlined,
                            color: accentTeal,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _referenceDocumentName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: navy,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (!_isRepeatAttempt)
                            IconButton(
                              key: const Key('replace_speech_document'),
                              tooltip: 'Replace document',
                              onPressed: _isExtractingDocument
                                  ? null
                                  : _chooseSpeechDocument,
                              icon: const Icon(Icons.swap_horiz_rounded),
                            ),
                          if (!_isRepeatAttempt)
                            IconButton(
                              key: const Key('remove_speech_document'),
                              tooltip: 'Remove document',
                              onPressed: _isExtractingDocument
                                  ? null
                                  : _removeSpeechDocument,
                              icon: const Icon(Icons.close_rounded),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('speech_content'),
                    controller: _speechContentController,
                    readOnly: _isRepeatAttempt,
                    minLines: 4,
                    maxLines: 8,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Reference script text',
                      hintText: 'Type, paste, or upload your speech script',
                      helperText: _isRepeatAttempt
                          ? 'Read-only reference script'
                          : 'Uploaded text can be corrected before continuing.',
                      helperMaxLines: 3,
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return _isRepeatAttempt
                            ? 'Saved reference script unavailable. Start a new topic with a reference script.'
                            : 'Please type, paste, or upload your reference script.';
                      }
                      if (value.trim().length >
                          ScriptComparisonService.maxTextCharacters) {
                        return 'The reference script is too long.';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
        ] else if (_speechType == 'Impromptu') ...[
          const SizedBox(height: 12),
          const InfoBanner(
            icon: Icons.bolt_rounded,
            title: 'No script needed',
            message:
                'Impromptu rehearsal continues without a reference script.',
            color: accentTeal,
          ),
        ],
        const SizedBox(height: 16),
        const InfoBanner(
          key: Key('automatic_language_notice'),
          icon: Icons.translate_rounded,
          title: 'Speech delivery: English',
          message:
              'Language recognition: Automatic. Filipino and Bisaya expressions can still be recognized.',
        ),
        const SizedBox(height: 16),
        _DropdownField(
          key: const Key('duration'),
          label: 'Target duration',
          hint: 'Select target duration',
          icon: Icons.timer_outlined,
          value: _duration,
          items: _durations,
          onChanged: (value) => setState(() => _duration = value),
        ),
      ],
    ),
  );

  Widget _monitoringPreferences(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Monitoring Preferences',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 6),
      const Text(
        'Choose the delivery measurements you want to review after rehearsal.',
        style: TextStyle(color: mutedText),
      ),
      const SizedBox(height: 18),
      Card(
        child: Column(
          children: [
            SwitchListTile(
              key: const Key('pace_monitoring'),
              title: const Text('Speaking pace'),
              subtitle: const Text('Transcript-based words per minute'),
              secondary: const Icon(Icons.speed_rounded, color: primaryBlue),
              value: _pace,
              onChanged: (value) => setState(() => _pace = value),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              key: const Key('filler_monitoring'),
              title: const Text('Filler words'),
              subtitle: const Text('Selected localized filler expressions'),
              secondary: const Icon(
                Icons.chat_bubble_outline,
                color: primaryBlue,
              ),
              value: _fillers,
              onChanged: (value) => setState(() => _fillers = value),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              key: const Key('body_monitoring'),
              title: const Text('Posture'),
              subtitle: const Text('Upper-body posture and stance'),
              secondary: const Icon(
                Icons.accessibility_new_rounded,
                color: primaryBlue,
              ),
              value: _body,
              onChanged: (value) => setState(() => _body = value),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              key: const Key('camera_attention_monitoring'),
              title: const Text('Camera-facing orientation'),
              subtitle: const Text('Estimated head direction (Android)'),
              secondary: const Icon(Icons.face_outlined, color: primaryBlue),
              value: _cameraAttention,
              onChanged: (value) => setState(() => _cameraAttention = value),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Card(
        child: SwitchListTile(
          key: const Key('setup_live_feedback'),
          title: const Text('Live feedback'),
          subtitle: const Text('Optional coaching alerts during rehearsal'),
          secondary: const Icon(
            Icons.tips_and_updates_outlined,
            color: accentTeal,
          ),
          value: _live,
          onChanged: (value) => setState(() => _live = value),
        ),
      ),
      const SizedBox(height: 12),
      const InfoBanner(
        icon: Icons.info_outline,
        title: 'Final report',
        message:
            'Live feedback is optional. Turning it off keeps your selected final measurements. Internet is required to start and to transcribe your speech.',
      ),
    ],
  );
}

class _DropdownField extends StatelessWidget {
  const _DropdownField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
    this.readOnly = false,
  });

  final String label;
  final String hint;
  final IconData icon;
  final String? value;
  final List<String> items;
  final ValueChanged<String> onChanged;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      isDense: false,
      itemHeight: null,
      dropdownColor: surface,
      iconEnabledColor: mutedText,
      iconDisabledColor: mutedText,
      icon: Icon(readOnly ? Icons.lock_outline_rounded : Icons.arrow_drop_down),
      style: const TextStyle(
        color: Colors.black,
        fontSize: 16,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
      hint: Text(hint, style: const TextStyle(color: mutedText, fontSize: 14)),
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        prefixIcon: Icon(icon),
      ),
      // Menu items have touch-friendly padding; selected values use their
      // own unpadded layout so the closed field cannot clip its text.
      selectedItemBuilder: (context) => [
        for (final item in items)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              item,
              key: ValueKey('setup_selected_$item'),
              style: const TextStyle(color: Colors.black),
            ),
          ),
      ],
      items: items
          .map(
            (item) => DropdownMenuItem(
              value: item,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(item, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
          )
          .toList(),
      onChanged: readOnly
          ? null
          : (value) {
              if (value != null) onChanged(value);
            },
      validator: (value) => value == null
          ? (readOnly
                ? 'Saved $label is unavailable. Start a new topic.'
                : 'Please choose $label.')
          : null,
    );
  }
}

class DeviceCheckScreen extends StatefulWidget {
  const DeviceCheckScreen({
    super.key,
    this.returnToPreview = false,
    this.cameraAvailabilityCheck,
    this.microphoneAvailabilityCheck,
  });

  final bool returnToPreview;
  final Future<bool> Function()? cameraAvailabilityCheck;
  final Future<bool> Function()? microphoneAvailabilityCheck;

  @override
  State<DeviceCheckScreen> createState() => _DeviceCheckScreenState();
}

class _DeviceCheckScreenState extends State<DeviceCheckScreen> {
  bool _checking = false;
  int _activeCheck = -1;
  InternetConnectivity? _internetConnectivity;
  StreamSubscription<bool>? _internetSubscription;
  AppLifecycleListener? _lifecycleListener;
  bool? _internetAvailable;
  bool _connectivityInitialized = false;
  bool _enforceDeviceReadiness = true;
  bool? _cameraAvailable;
  bool? _microphoneAvailable;
  String _cameraCheckStatus = 'Waiting';
  String _microphoneCheckStatus = 'Waiting';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_connectivityInitialized) return;
    _connectivityInitialized = true;
    final timing = AppTimingScope.of(context);
    _internetConnectivity = timing.internetConnectivity;
    _enforceDeviceReadiness = timing.enforceDeviceReadiness;
    _lifecycleListener = AppLifecycleListener(
      onResume: _resumeInternetMonitoring,
      onPause: _pauseInternetMonitoring,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeChecks());
    });
  }

  Future<void> _initializeChecks() async {
    await _recheck();
    if (!mounted) return;
    _startInternetMonitoring();
  }

  void _startInternetMonitoring() {
    if (_internetSubscription != null) return;
    _internetSubscription = _internetConnectivity!.statusChanges.listen(
      _handleInternetStatus,
    );
  }

  void _pauseInternetMonitoring() {
    final subscription = _internetSubscription;
    _internetSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }

  void _resumeInternetMonitoring() {
    _startInternetMonitoring();
    unawaited(_refreshInternet());
  }

  Future<void> _recheck() async {
    if (!mounted || _checking) return;
    setState(() {
      _checking = true;
      _activeCheck = 0;
      _cameraAvailable = null;
      _microphoneAvailable = null;
      _cameraCheckStatus = 'Checking...';
      _microphoneCheckStatus = 'Waiting';
    });
    final stepDuration = AppTimingScope.of(context).deviceCheckDuration;
    final cameraResult = _enforceDeviceReadiness
        ? await _checkCameraAvailability()
        : (available: true, status: 'Ready');
    await Future<void>.delayed(stepDuration);
    if (!mounted) return;
    setState(() {
      _cameraAvailable = cameraResult.available;
      _cameraCheckStatus = cameraResult.status;
      _activeCheck = 1;
      _microphoneCheckStatus = 'Checking...';
    });
    final microphoneResult = _enforceDeviceReadiness
        ? await _checkMicrophoneAvailability()
        : (available: true, status: 'Ready');
    await Future<void>.delayed(stepDuration);
    if (!mounted) return;
    setState(() {
      _microphoneAvailable = microphoneResult.available;
      _microphoneCheckStatus = microphoneResult.status;
    });
    setState(() => _activeCheck = 2);
    final available = await _checkInternet();
    await Future<void>.delayed(stepDuration);
    if (!mounted) return;
    setState(() {
      _internetAvailable = available;
      _checking = false;
      _activeCheck = -1;
    });
  }

  Future<({bool available, String status})> _checkCameraAvailability() async {
    try {
      final injected = widget.cameraAvailabilityCheck;
      if (injected != null) {
        final available = await injected();
        return (
          available: available,
          status: available ? 'Ready' : 'Camera unavailable',
        );
      }
      final permission = await Permission.camera.request();
      if (!permission.isGranted) {
        return (available: false, status: 'Permission needed');
      }
      final cameras = await availableCameras();
      return cameras.isEmpty
          ? (available: false, status: 'Camera unavailable')
          : (available: true, status: 'Ready');
    } catch (_) {
      return (available: false, status: 'Camera unavailable');
    }
  }

  Future<({bool available, String status})>
  _checkMicrophoneAvailability() async {
    try {
      final injected = widget.microphoneAvailabilityCheck;
      if (injected != null) {
        final available = await injected();
        return (
          available: available,
          status: available ? 'Ready' : 'Microphone unavailable',
        );
      }
      final service = AmbientNoiseService(
        config: const AmbientNoiseConfig(
          sampleDuration: Duration(milliseconds: 900),
        ),
      );
      try {
        final result = await service.check();
        return result.level == null
            ? (available: false, status: 'Microphone unavailable')
            : (available: true, status: 'Ready');
      } finally {
        await service.dispose();
      }
    } catch (_) {
      return (available: false, status: 'Microphone unavailable');
    }
  }

  Future<bool> _checkInternet() async {
    try {
      return await _internetConnectivity!.check();
    } catch (_) {
      return false;
    }
  }

  Future<void> _refreshInternet() async {
    final available = await _checkInternet();
    if (!mounted) return;
    _handleInternetStatus(available);
  }

  void _handleInternetStatus(bool available) {
    if (!mounted || _internetAvailable == available) return;
    setState(() => _internetAvailable = available);
  }

  String get _internetStatus {
    if (_checking && _activeCheck == 2) return 'Checking...';
    if (_checking && _activeCheck < 2) return 'Waiting';
    if (_internetAvailable == null) return 'Checking...';
    return _internetAvailable! ? 'Available' : 'Not available';
  }

  @override
  void dispose() {
    _pauseInternetMonitoring();
    _lifecycleListener?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final setup = AppStateScope.of(context).currentSetup;
    final selectedMonitoring = setup == null
        ? <String>[]
        : <String>[
            if (setup.monitorFillers) 'Filler words',
            if (setup.monitorPace) 'Speaking pace',
            if (setup.monitorBodyLanguage) 'Posture',
            if (setup.monitorCameraAttention) 'Camera-facing orientation',
          ];
    return Scaffold(
      appBar: AppBar(title: const Text('Device Check')),
      body: SafeArea(
        child: SingleChildScrollView(
          child: PageFrame(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PracticeStepIndicator(step: 3),
                const SizedBox(height: 24),
                Text(
                  'Readiness Check',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 7),
                Text(
                  setup == null
                      ? 'Review the device checks below.'
                      : 'Device check for “${setup.speechTitle}”',
                  style: const TextStyle(
                    color: Color(0xFF617085),
                    fontSize: 15,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 22),
                StatusCard(
                  icon: Icons.videocam_outlined,
                  title: 'Camera',
                  status: _cameraCheckStatus,
                  isChecking: _checking && _activeCheck == 0,
                  isPending: _cameraAvailable == null && _activeCheck != 0,
                  isSuccessful: _cameraAvailable != false,
                ),
                const SizedBox(height: 10),
                StatusCard(
                  icon: Icons.mic_none_rounded,
                  title: 'Microphone',
                  status: _microphoneCheckStatus,
                  isChecking: _checking && _activeCheck == 1,
                  isPending: _microphoneAvailable == null && _activeCheck != 1,
                  isSuccessful: _microphoneAvailable != false,
                ),
                const SizedBox(height: 10),
                StatusCard(
                  icon: _internetAvailable == false
                      ? Icons.cloud_off_outlined
                      : Icons.cloud_done_outlined,
                  title: 'Internet for Speech Processing',
                  status: _internetStatus,
                  isChecking:
                      (_checking && _activeCheck == 2) ||
                      (!_checking && _internetAvailable == null),
                  isPending: _checking && _activeCheck < 2,
                  isSuccessful: _internetAvailable != false,
                ),
                const SizedBox(height: 12),
                const InfoBanner(
                  icon: Icons.volume_down_outlined,
                  title: 'Ambient noise check',
                  message:
                      "Tap Continue to preview. Check framing and background noise, then tap I'm Ready for the countdown.",
                ),
                if (_cameraAvailable == false ||
                    _microphoneAvailable == false) ...[
                  const SizedBox(height: 12),
                  InfoBanner(
                    icon: Icons.warning_amber_rounded,
                    title: 'Device attention needed',
                    message: [
                      if (_cameraAvailable == false)
                        'Camera not detected or unavailable. Allow Camera access in Android Settings, then retry.',
                      if (_microphoneAvailable == false)
                        'Microphone unavailable. Allow Microphone access, close other recording apps, then retry.',
                    ].join(' '),
                    color: errorRed,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      key: const Key('open_device_permissions'),
                      onPressed: openAppSettings,
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Open App Settings'),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                const SectionHeader('Before you begin'),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const _Instruction(
                          icon: Icons.face_retouching_natural,
                          text: 'Keep face and upper body visible',
                        ),
                        const _Instruction(
                          icon: Icons.volume_down_outlined,
                          text: 'Use a reasonably quiet place',
                        ),
                        const _Instruction(
                          icon: Icons.stay_current_portrait_rounded,
                          text: 'Keep phone stable',
                        ),
                        const _Instruction(
                          icon: Icons.center_focus_strong_rounded,
                          text: 'Look toward the camera',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                InfoBanner(
                  icon: Icons.tune_rounded,
                  title: 'Selected monitoring',
                  message: selectedMonitoring.isEmpty
                      ? 'No detection categories selected.'
                      : selectedMonitoring.join(' • '),
                  color: primaryBlue,
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  key: const Key('start_rehearsal'),
                  onPressed:
                      setup == null ||
                          _checking ||
                          _internetAvailable != true ||
                          _cameraAvailable != true ||
                          _microphoneAvailable != true
                      ? null
                      : () {
                          if (widget.returnToPreview) {
                            Navigator.of(context).pop();
                            return;
                          }
                          final timing = AppTimingScope.of(context);
                          Navigator.of(context).push(
                            _practiceReadinessRoute(
                              context,
                              (_) => RehearsalScreen(
                                rehearsalClock: timing.rehearsalClockFactory
                                    ?.call(),
                                internetConnectivity: _internetConnectivity,
                                enforceDeviceReadiness: _enforceDeviceReadiness,
                                audioRecorder: timing
                                    .rehearsalAudioRecorderFactory
                                    ?.call(),
                                liveTranscriptionService:
                                    timing.liveTranscriptionService,
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    widget.returnToPreview
                        ? 'Back to Preview'
                        : 'Continue to preview',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 54),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _checking
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('recheck'),
                        onPressed: _checking ? null : _recheck,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(_checking ? 'Checking...' : 'Recheck'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Instruction extends StatelessWidget {
  const _Instruction({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, color: primaryBlue, size: 21),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

double _cameraFrameWidth(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  if (size.width <= size.height) return 430;
  final usableHeight =
      size.height -
      MediaQuery.paddingOf(context).vertical -
      kToolbarHeight -
      80;
  return (usableHeight.clamp(140.0, 405.0) * 16 / 9).clamp(0.0, 720.0);
}

class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard({
    required this.readyFocus,
    required this.busy,
    required this.starting,
    required this.onReady,
    required this.onDeviceCheck,
    required this.noiseChecking,
    required this.noiseResult,
    required this.enforceDeviceReadiness,
    required this.cameraReady,
    required this.cameraStatus,
    required this.onRetryCamera,
    required this.onOpenSettings,
  });

  final bool busy;
  final bool starting;
  final VoidCallback onReady;
  final FocusNode readyFocus;
  final VoidCallback onDeviceCheck;
  final bool noiseChecking;
  final AmbientNoiseResult? noiseResult;
  final bool enforceDeviceReadiness;
  final bool cameraReady;
  final String cameraStatus;
  final VoidCallback onRetryCamera;
  final VoidCallback onOpenSettings;

  bool get _microphoneReady => noiseResult?.level != null;

  bool get _devicesReady =>
      !enforceDeviceReadiness || (cameraReady && _microphoneReady);

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('rehearsal_readiness'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF102A43),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF294966)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PracticeStepIndicator(step: 3, dark: true),
          const SizedBox(height: 14),
          const Text(
            'Get comfortable before you begin',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Keep your face and upper body in frame. Adjust your phone, lighting, and posture.',
            style: TextStyle(color: Color(0xFFBDD0E2), height: 1.5),
          ),
          const SizedBox(height: 10),
          const Text(
            'Rehearsal has not started. Noise samples are not saved or uploaded.',
            style: TextStyle(color: cyanAccent, fontSize: 12),
          ),
          const SizedBox(height: 12),
          _AmbientNoiseStatus(checking: noiseChecking, result: noiseResult),
          if (enforceDeviceReadiness && !cameraReady) ...[
            const SizedBox(height: 12),
            _ReadinessIssue(
              key: const Key('camera_unavailable_notice'),
              icon: Icons.videocam_off_outlined,
              message: cameraStatus,
              actionLabel: 'Retry Camera',
              onAction: busy ? null : onRetryCamera,
            ),
          ],
          if (enforceDeviceReadiness && !_microphoneReady) ...[
            const SizedBox(height: 10),
            _ReadinessIssue(
              key: const Key('microphone_unavailable_notice'),
              icon: Icons.mic_off_outlined,
              message:
                  'Microphone unavailable. Allow microphone access and close other recording apps, then wait for the automatic check.',
            ),
          ],
          if (enforceDeviceReadiness && !_devicesReady)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const Key('preview_open_permissions'),
                onPressed: onOpenSettings,
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Permission instructions'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFBDD0E2),
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('ready_rehearsal'),
            focusNode: readyFocus,
            onPressed: busy || !_devicesReady ? null : onReady,
            style: FilledButton.styleFrom(
              backgroundColor: cyanAccent,
              foregroundColor: navy,
              minimumSize: const Size(double.infinity, 52),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(starting ? 'Starting...' : "I'm Ready"),
          ),
          Center(
            child: TextButton(
              key: const Key('preview_device_check'),
              onPressed: busy ? null : onDeviceCheck,
              child: const Text(
                'Device Check',
                style: TextStyle(color: Color(0xFFBDD0E2)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadinessIssue extends StatelessWidget {
  const _ReadinessIssue({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: errorRed.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: errorRed.withValues(alpha: .45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: const Color(0xFFFF9A94), size: 21),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Color(0xFFF2F6FA),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(foregroundColor: cyanAccent),
                child: Text(actionLabel!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AmbientNoiseStatus extends StatelessWidget {
  const _AmbientNoiseStatus({required this.checking, required this.result});

  final bool checking;
  final AmbientNoiseResult? result;

  @override
  Widget build(BuildContext context) {
    final level = result?.level;
    final firstCheck = checking && result == null;
    final label = firstCheck
        ? 'Checking...'
        : switch (level) {
            AmbientNoiseLevel.quiet => 'Quiet',
            AmbientNoiseLevel.moderate => 'Moderate',
            AmbientNoiseLevel.noisy => 'Noisy',
            null => result == null ? 'Not checked' : 'Unavailable',
          };
    final message = firstCheck
        ? 'Stay silent for about 3 seconds while we listen to the room.'
        : switch (level) {
            AmbientNoiseLevel.quiet => 'Quiet enough to begin.',
            AmbientNoiseLevel.moderate =>
              'Some background noise. A quieter spot may help.',
            AmbientNoiseLevel.noisy =>
              'Try a quieter place. You can still continue.',
            null =>
              result?.message ?? 'Check your surroundings before starting.',
          };
    final color = firstCheck || level == AmbientNoiseLevel.quiet
        ? cyanAccent
        : const Color(0xFFFFC178);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.graphic_eq_rounded, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Ambient noise: $label',
                key: const Key('ambient_noise_status'),
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(message, style: const TextStyle(color: Color(0xFFBDD0E2))),
        const SizedBox(height: 6),
        const Text(
          'Updates automatically before rehearsal. Stay silent to check the room.',
          style: TextStyle(color: Color(0xFFBDD0E2), fontSize: 12),
        ),
      ],
    );
  }
}

class RehearsalScreen extends StatefulWidget {
  const RehearsalScreen({
    super.key,
    this.internetConnectivity,
    this.audioRecorder,
    this.ambientNoiseService,
    this.liveTranscriptionService,
    this.liveChunkTemporaryDirectory,
    this.liveFeedbackFactory,
    this.screenAwakeController,
    this.postureLandmarker,
    this.postureThresholds = const PostureThresholds(),
    this.posturePerformanceConfig = const PosturePerformanceConfig(),
    this.enforceDeviceReadiness = true,
    this.rehearsalClock,
  });

  final InternetConnectivity? internetConnectivity;
  final RehearsalAudioRecorder? audioRecorder;
  final AmbientNoiseService? ambientNoiseService;
  final GroqTranscriptionService? liveTranscriptionService;
  final Future<Directory> Function()? liveChunkTemporaryDirectory;
  final ScreenAwakeController? screenAwakeController;
  final PostureLandmarker? postureLandmarker;
  final PostureThresholds postureThresholds;
  final PosturePerformanceConfig posturePerformanceConfig;
  final bool enforceDeviceReadiness;
  final Stopwatch? rehearsalClock;
  final LiveFillerFeedbackService Function(
    GroqTranscriptionService,
    void Function(String)?,
    void Function(LivePaceUpdate)?,
    Duration,
  )?
  liveFeedbackFactory;

  @override
  State<RehearsalScreen> createState() => _RehearsalScreenState();
}

class _RehearsalScreenState extends State<RehearsalScreen> {
  Timer? _timer;
  Timer? _alertTimer;
  Timer? _performanceAlertTimer;
  Timer? _countdownTimer;
  final _readyFocus = FocusNode(debugLabel: 'Rehearsal ready');
  final _cancelFocus = FocusNode(debugLabel: 'Cancel countdown');
  final _micFocus = FocusNode(debugLabel: 'Rehearsal microphone');

  void _focusAfterLayout(FocusNode node) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _leaving ||
          _ending ||
          node.context == null ||
          !node.canRequestFocus ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      node.requestFocus();
      unawaited(Scrollable.ensureVisible(node.context!, alignment: .5));
    });
  }

  int? _countdown;
  bool _hasStarted = false;
  bool _starting = false;
  bool _checkingReadiness = false;
  int _readinessGeneration = 0;
  bool _leaving = false;
  AppLifecycleListener? _readinessLifecycle;
  late final InternetConnectivity _internetConnectivity;
  late final ScreenAwakeController _screenAwakeController;
  bool _screenAwake = false;
  int _elapsedSeconds = 0;
  int? _targetDurationSeconds;
  bool _targetDurationLoaded = false;
  bool _thirtySecondWarningShown = false;
  bool _paused = false;
  bool _restarting = false;
  bool _changingMicrophone = false;
  bool _recording = false;
  bool _cameraReady = false;
  bool _microphoneEnabled = true;
  bool _speechAudioIncomplete = false;
  bool _noticePendingResume = false;
  DialogRoute<bool>? _muteWarning;
  bool _cameraEnabled = true;
  bool _transcribing = false;
  CameraController? _cameraController;
  String _cameraStatus = 'Waiting for camera permission...';
  String? _audioRecordingError;
  Future<void>? _audioStartFuture;
  bool _ending = false;
  bool _endDialogOpen = false;
  String? _livePaceLabel;
  double? _livePaceWpm;
  int? _lastLivePaceUpdateSeconds;
  // Display freshness only: final WPM and live rolling-average math are unchanged.
  static const _livePaceValidity = Duration(seconds: 30);
  String _posture = 'Position yourself';
  bool _postureStreamActive = false;
  bool _postureLandmarkerInitialized = false;
  bool _visualStarting = false;
  Future<bool>? _visualPreparation;
  int _lastNativeFrameTimestamp = 0;
  int _postureGeneration = 0;
  late final PostureLandmarker _postureLandmarker;
  late final PostureSessionTracker _postureTracker;
  late final CameraFramingTracker _cameraFramingTracker;
  late final CameraFramingSummaryTracker _framingSummary;
  late final PostureWarningController _postureWarningController;
  final CameraFramingWarningController _framingWarningController =
      CameraFramingWarningController();
  final PostureWarningController _faceMissingWarningController =
      PostureWarningController();
  final ValueNotifier<CameraFramingState?> _framingWarning = ValueNotifier(
    null,
  );
  final ValueNotifier<PostureWarningType?> _faceMissingWarning = ValueNotifier(
    null,
  );
  late final PoseFrameGate _postureFrameGate;
  final PosePerformanceDiagnostics _postureDiagnostics =
      PosePerformanceDiagnostics();
  final VisualCoverageDiagnostics _visualCoverageDiagnostics =
      VisualCoverageDiagnostics();
  Timer? _postureDiagnosticsTimer;
  final ValueNotifier<String> _postureStatus = ValueNotifier(
    'Position yourself',
  );
  final ValueNotifier<CameraFramingState> _cameraFramingStatus = ValueNotifier(
    CameraFramingState.unavailable,
  );
  final ValueNotifier<PostureWarningType?> _postureWarning = ValueNotifier(
    null,
  );
  late final Stopwatch _postureClock;
  int _invalidPoseSamples = 0;
  int _invalidFaceSamples = 0;
  int _skippedVisualFrames = 0;
  Duration? _visualInitializationDelay;
  final FaceAttentionTracker _faceTracker = FaceAttentionTracker();
  final FaceAttentionWarningController _faceWarningController =
      FaceAttentionWarningController();
  final ValueNotifier<FaceAttentionState> _faceStatus = ValueNotifier(
    FaceAttentionState.unavailable,
  );
  final ValueNotifier<bool> _faceWarning = ValueNotifier(false);
  Timer? _faceWatchdog;
  final Map<String, int> _gestureCounts = {};
  late final RehearsalAudioRecorder _audioRecorder;
  GroqTranscriptionService? _liveTranscriber;
  LiveFillerFeedbackService? _liveFillerFeedback;
  StreamSubscription<Uint8List>? _liveChunksSubscription;
  late final AmbientNoiseService _ambientNoise;
  AmbientNoiseResult? _noiseResult;
  bool _noiseChecking = false;
  bool _noiseAllowed = false;
  bool _previewInForeground = true;
  bool _cameraPreparationComplete = false;
  int _noiseGeneration = 0;
  Timer? _noiseRefreshTimer;
  final _microphoneLevel = ValueNotifier<double>(0);
  StreamSubscription<double>? _levelSubscription;
  final _transcriptionService = AppConfig.createTranscriber(live: false);
  String? _alert;
  String? _performanceAlert;
  Color _alertColor = primaryBlue;
  IconData _alertIcon = Icons.info_outline_rounded;

  @override
  void initState() {
    super.initState();
    _postureClock = widget.rehearsalClock ?? Stopwatch();
    _audioRecorder =
        widget.audioRecorder ??
        RehearsalAudioRecorder(
          capturePcmWithoutLiveChunks: !AppConfig.usesGroq,
        );
    _ambientNoise = widget.ambientNoiseService ?? AmbientNoiseService();
    _internetConnectivity =
        widget.internetConnectivity ?? const InternetConnectivityService();
    _screenAwakeController =
        widget.screenAwakeController ?? const ScreenAwakeService();
    _postureLandmarker =
        widget.postureLandmarker ?? MethodChannelPostureLandmarker();
    _postureTracker = PostureSessionTracker(
      thresholds: widget.postureThresholds,
    );
    _cameraFramingTracker = CameraFramingTracker();
    _framingSummary = CameraFramingSummaryTracker(
      maximumSampleGap: widget.postureThresholds.maximumSampleGap,
    );
    _postureWarningController = PostureWarningController();
    _postureFrameGate = PoseFrameGate(
      minimumInterval: widget.posturePerformanceConfig.analysisInterval,
    );
    _readinessLifecycle = AppLifecycleListener(
      onInactive: () {
        if (!_hasStarted && !_starting) _cancelCountdown(resumeNoise: false);
      },
      onPause: () {
        _previewInForeground = false;
        if (_hasStarted) {
          // Background audio continuity is platform-dependent; do not rank a
          // potentially incomplete capture as a complete speech measurement.
          if (!_ending && !_paused) {
            // A live region first inserted in the background can be missed.
            // Deferring only its presentation also avoids replaying a prior mute.
            if (!_speechAudioIncomplete) _noticePendingResume = true;
            setState(() => _speechAudioIncomplete = true);
          }
          unawaited(_disableScreenAwake());
          unawaited(_stopPostureAnalysis(closeLandmarker: false));
        }
        if (!_hasStarted) {
          unawaited(_stopAmbientNoise());
        }
      },
      onResume: () {
        _previewInForeground = true;
        if (_noticePendingResume) setState(() => _noticePendingResume = false);
        if (_hasStarted && !_ending) {
          unawaited(_enableScreenAwake());
          unawaited(_startPostureAnalysis());
        }
        unawaited(_resumeAmbientNoise());
      },
    );
    // Avoid overlapping camera and microphone permission prompts.
    unawaited(
      _prepareCamera().then((_) {
        _cameraPreparationComplete = true;
        return _resumeAmbientNoise();
      }),
    );
  }

  bool get _canSampleNoise =>
      mounted &&
      !_leaving &&
      !_hasStarted &&
      !_starting &&
      !_checkingReadiness &&
      _countdown == null &&
      _previewInForeground &&
      _cameraPreparationComplete &&
      ModalRoute.of(context)?.isCurrent != false;

  Future<void> _stopAmbientNoise() {
    _noiseAllowed = false;
    _noiseGeneration++;
    _noiseRefreshTimer?.cancel();
    _postureDiagnosticsTimer?.cancel();
    return _ambientNoise.stop();
  }

  Future<void> _resumeAmbientNoise() async {
    if (!_canSampleNoise) return;
    if (_noiseChecking) await _stopAmbientNoise();
    _noiseRefreshTimer?.cancel();
    if (!_canSampleNoise) return;
    _noiseAllowed = true;
    await _checkAmbientNoise();
  }

  Future<void> _checkAmbientNoise() async {
    if (!_canSampleNoise || _noiseChecking || !_noiseAllowed) {
      return;
    }
    final generation = _noiseGeneration;
    setState(() {
      _noiseChecking = true;
    });
    final result = await _ambientNoise.check();
    if (!mounted || _leaving) return;
    setState(() {
      _noiseChecking = false;
      // An interrupted refresh must not replace a completed Noisy result
      // just before the continue-anyway confirmation is evaluated.
      if (generation == _noiseGeneration) _noiseResult = result;
    });
    if (_canSampleNoise && _noiseAllowed && generation == _noiseGeneration) {
      _noiseRefreshTimer = Timer(
        result.level == null
            ? _ambientNoise.config.errorRetryDelay
            : _ambientNoise.config.refreshDelay,
        () => unawaited(_checkAmbientNoise()),
      );
    }
  }

  void _cancelCountdown({bool resumeNoise = true}) {
    final wasCounting = _countdown != null;
    _readinessGeneration++;
    _countdownTimer?.cancel();
    if (mounted) {
      setState(() {
        _countdown = null;
        _checkingReadiness = false;
      });
    }
    if (wasCounting) _focusAfterLayout(_readyFocus);
    if (resumeNoise) unawaited(_resumeAmbientNoise());
  }

  Future<void> _beginCountdown() async {
    if (_hasStarted || _starting || _checkingReadiness || _countdown != null) {
      return;
    }
    if (widget.enforceDeviceReadiness && !_cameraReady) {
      _showAlert(
        'Camera not detected or unavailable. Check permission, then retry.',
        errorRed,
        icon: Icons.videocam_off_outlined,
      );
      return;
    }
    if (widget.enforceDeviceReadiness && _noiseResult?.level == null) {
      _showAlert(
        'Microphone unavailable. Check permission or close other recording apps.',
        errorRed,
        icon: Icons.mic_off_outlined,
      );
      return;
    }
    final generation = ++_readinessGeneration;
    setState(() => _checkingReadiness = true);
    await _stopAmbientNoise();
    if (!mounted || _leaving || generation != _readinessGeneration) return;
    if (_noiseResult?.level == AmbientNoiseLevel.noisy) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Noisy environment'),
          content: const Text(
            'Background noise may affect your transcript. Move somewhere quieter, or continue anyway.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              key: const Key('continue_noisy_rehearsal'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue anyway'),
            ),
          ],
        ),
      );
      if (!mounted || _leaving) return;
      if (generation != _readinessGeneration) {
        unawaited(_resumeAmbientNoise());
        return;
      }
      if (proceed != true) {
        setState(() => _checkingReadiness = false);
        unawaited(_resumeAmbientNoise());
        return;
      }
    }
    final online = await _checkInternet();
    if (!mounted || _leaving || generation != _readinessGeneration) return;
    setState(() => _checkingReadiness = false);
    if (!online) {
      unawaited(_resumeAmbientNoise());
      _showAlert(
        'Internet is unavailable. Reconnect before starting speech processing.',
        warningOrange,
        icon: Icons.cloud_off_outlined,
      );
      return;
    }
    setState(() => _countdown = 3);
    _focusAfterLayout(_cancelFocus);
    // Load the existing models during the countdown, without starting the
    // image stream or counting any rehearsal/analysis time yet.
    final setup = AppStateScope.of(context, listen: false).currentSetup;
    if (_cameraReady && _cameraEnabled && _previewInForeground) {
      unawaited(
        _prepareVisualLandmarkers(
          pose: setup?.monitorBodyLanguage == true,
          face: setup?.monitorCameraAttention == true,
        ),
      );
    }
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _leaving) {
        timer.cancel();
        return;
      }
      if (_countdown! > 1) {
        setState(() => _countdown = _countdown! - 1);
      } else {
        timer.cancel();
        setState(() {
          _countdown = null;
          _starting = true;
        });
        _audioStartFuture = _startAfterCountdown();
      }
    });
  }

  Future<void> _startAfterCountdown() async {
    await _startAudioRecording();
    if (!mounted || _leaving) return;
    if (!_audioRecorder.hasStarted) {
      setState(() {
        _starting = false;
        _recording = false;
        _hasStarted = false;
      });
      _focusAfterLayout(_readyFocus);
      unawaited(_resumeAmbientNoise());
      return;
    }
    _resetPostureSession();
    setState(() {
      _elapsedSeconds = 0;
      _hasStarted = true;
      _starting = false;
    });
    _focusAfterLayout(_micFocus);
    unawaited(_enableScreenAwake());
    unawaited(_startPostureAnalysis());
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _handleTimerTick(),
    );
  }

  void _leavePreview() {
    if (_hasStarted || _leaving) return;
    _leaving = true;
    _cancelCountdown();
    unawaited(_disableScreenAwake());
    Navigator.of(context).pop();
  }

  Future<void> _enableScreenAwake() async {
    if (_screenAwake) return;
    try {
      await _screenAwakeController.enable();
      _screenAwake = true;
    } catch (_) {
      // Screen timeout is non-critical; rehearsal must keep running.
    }
  }

  Future<void> _disableScreenAwake() async {
    _screenAwake = false;
    try {
      await _screenAwakeController.disable();
    } catch (_) {
      // Never block navigation or cleanup on a platform wakelock error.
    }
  }

  Future<bool> _checkInternet() async {
    try {
      return await _internetConnectivity.check();
    } catch (_) {
      return false;
    }
  }

  Future<void> _startAudioRecording() async {
    await _cancelMicrophoneLevelUpdates();
    if (!mounted || _leaving) return;
    _microphoneLevel.value = 0;
    try {
      final setup = AppStateScope.of(context, listen: false).currentSetup!;
      final useLiveChunks =
          setup.enableLiveFeedback &&
          (AppConfig.hasTranscriptionKey ||
              widget.liveTranscriptionService != null) &&
          (setup.monitorFillers || setup.monitorPace);
      await _audioRecorder.start(enableLiveChunks: useLiveChunks);
      if (!mounted || _leaving) return;
      // The monotonic session clock begins only after the recorder starts.
      _postureClock
        ..reset()
        ..start();
      if (kDebugMode) debugPrint('Rehearsal recording started');
      if (useLiveChunks) _startLiveFillerFeedback();
      _levelSubscription = _audioRecorder.levels.listen(
        (level) {
          if (!mounted) return;
          _microphoneLevel.value =
              _microphoneEnabled && !_ending && !_restarting ? level : 0;
        },
        onError: (Object _) {
          if (mounted) _microphoneLevel.value = 0;
        },
        onDone: () {
          if (mounted) _microphoneLevel.value = 0;
        },
      );
      setState(() {
        _recording = true;
        _microphoneEnabled = true;
        _audioRecordingError = null;
      });
      if (!AppConfig.hasTranscriptionKey &&
          widget.liveTranscriptionService == null) {
        _showAlert(
          'Speech transcription is not configured. Visual analysis can still continue.',
          warningOrange,
          icon: Icons.cloud_off_outlined,
        );
      }
    } on AudioRecordingException catch (error) {
      if (!mounted) return;
      setState(() {
        _recording = false;
        _audioRecordingError = error.message;
      });
      _showAlert(error.message, errorRed, icon: Icons.mic_off_rounded);
    } catch (_) {
      if (!mounted) return;
      const message = 'SpeakSync could not start microphone recording.';
      setState(() {
        _recording = false;
        _audioRecordingError = message;
      });
      _showAlert(message, errorRed, icon: Icons.mic_off_rounded);
    }
  }

  Future<void> _cancelMicrophoneLevelUpdates() async {
    final subscription = _levelSubscription;
    _levelSubscription = null;
    if (subscription == null) return;
    try {
      await subscription.cancel().timeout(const Duration(seconds: 1));
    } catch (_) {
      // Some OEM recorder amplitude streams do not acknowledge cancellation.
      // Recording cleanup and restart must continue without that optional UI.
    }
  }

  void _startLiveFillerFeedback() {
    try {
      final setup = AppStateScope.of(context, listen: false).currentSetup!;
      final transcriber =
          widget.liveTranscriptionService ??
          AppConfig.createTranscriber(live: true);
      void onFiller(String word) {
        if (!mounted ||
            !_hasStarted ||
            _ending ||
            _paused ||
            _restarting ||
            !_microphoneEnabled) {
          return;
        }
        _showPerformanceAlert('Filler detected: $word');
      }

      void onPace(LivePaceUpdate update) {
        if (!mounted ||
            !_hasStarted ||
            _ending ||
            _paused ||
            _restarting ||
            !_microphoneEnabled) {
          return;
        }
        setState(() {
          _livePaceLabel = update.classification;
          _livePaceWpm = update.wordsPerMinute;
          _lastLivePaceUpdateSeconds = _elapsedSeconds;
        });
      }

      final fillerCallback = setup.monitorFillers ? onFiller : null;
      final paceCallback = setup.monitorPace ? onPace : null;

      final feedback =
          widget.liveFeedbackFactory?.call(
            transcriber,
            fillerCallback,
            paceCallback,
            _audioRecorder.chunkDuration,
          ) ??
          LiveFillerFeedbackService(
            transcriber: transcriber,
            temporaryDirectory: widget.liveChunkTemporaryDirectory,
            onFiller: fillerCallback,
            onPace: paceCallback,
            chunkDuration: _audioRecorder.chunkDuration,
          );
      _liveTranscriber = transcriber;
      _liveFillerFeedback = feedback;
      _liveChunksSubscription = _audioRecorder.chunks.listen(feedback.accept);
    } catch (_) {
      // Live feedback is optional. The full recording remains available.
      _liveTranscriber?.dispose();
      _liveTranscriber = null;
      _liveFillerFeedback = null;
    }
  }

  Future<void> _stopLiveFillerFeedback() async {
    final feedback = _liveFillerFeedback;
    final transcriber = _liveTranscriber;
    final subscription = _liveChunksSubscription;
    _liveFillerFeedback = null;
    _liveTranscriber = null;
    _liveChunksSubscription = null;
    _livePaceLabel = null;
    _livePaceWpm = null;
    _lastLivePaceUpdateSeconds = null;
    await subscription?.cancel();
    try {
      await feedback?.stop();
    } finally {
      transcriber?.dispose();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_targetDurationLoaded) return;
    final selectedDuration = AppStateScope.of(
      context,
      listen: false,
    ).currentSetup?.selectedDuration;
    _targetDurationSeconds = _parseTargetDuration(selectedDuration);
    _targetDurationLoaded = true;
  }

  int get _remainingSeconds {
    final target = _targetDurationSeconds;
    if (target == null) return _elapsedSeconds;
    return (target - _elapsedSeconds).clamp(0, target);
  }

  void _handleTimerTick() {
    if (!mounted || !_hasStarted || _paused || _ending) return;
    final target = _targetDurationSeconds;
    setState(() {
      _elapsedSeconds = _postureClock.elapsed.inSeconds;
      final lastPace = _lastLivePaceUpdateSeconds;
      if (lastPace != null &&
          _elapsedSeconds - lastPace >= _livePaceValidity.inSeconds) {
        _livePaceLabel = null;
        _livePaceWpm = null;
        _lastLivePaceUpdateSeconds = null;
      }
    });

    if (target == null) return;
    final remaining = _remainingSeconds;
    if (remaining <= 30 && remaining > 0 && !_thirtySecondWarningShown) {
      _thirtySecondWarningShown = true;
      _showAlert(
        '30 seconds remaining — your rehearsal is almost done',
        warningOrange,
        icon: Icons.timer_outlined,
      );
    }
    if (remaining == 0) {
      if (_endDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop(false);
      }
      _finishRehearsal();
    }
  }

  int? _parseTargetDuration(String? selectedDuration) {
    final minutes = int.tryParse((selectedDuration ?? '').split(' ').first);
    // Older runtime settings may contain the removed unlimited option.
    // Limit those rehearsals without modifying saved preferences or history.
    if (minutes == null || minutes <= 0) return 15 * 60;
    return minutes.clamp(1, 15) * 60;
  }

  void _showAlert(
    String message,
    Color color, {
    IconData icon = Icons.info_outline_rounded,
  }) {
    _alertTimer?.cancel();
    setState(() {
      _alert = message;
      _alertColor = color;
      _alertIcon = icon;
    });
    _alertTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) {
        setState(() {
          _alert = null;
        });
      }
    });
  }

  void _showPerformanceAlert(String message) {
    _performanceAlertTimer?.cancel();
    setState(() => _performanceAlert = message);
    _performanceAlertTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _performanceAlert = null);
    });
  }

  Future<void> _prepareCamera() async {
    if (mounted && !_leaving) {
      setState(() {
        _cameraReady = false;
        _cameraStatus = 'Checking camera access...';
      });
    }
    try {
      final cameraStatus = await Permission.camera.request();
      if (!mounted || _leaving) return;
      if (!cameraStatus.isGranted) {
        setState(() {
          _cameraReady = false;
          _cameraStatus =
              'Camera not detected or unavailable. Allow camera access in Android Settings, then retry.';
        });
        return;
      }
      final cameras = await availableCameras();
      if (!mounted || _leaving) return;
      if (cameras.isEmpty) {
        setState(() {
          _cameraReady = false;
          _cameraStatus = 'Camera not detected or unavailable.';
        });
        return;
      }

      final selectedCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      _cameraController = CameraController(
        selectedCamera,
        // `max` sent multi-megapixel YUV buffers across the platform channel
        // for each pose request. `high` keeps a sharp preview while avoiding
        // that unnecessary bandwidth on physical phones.
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );
      await _cameraController!.initialize();
      if (!mounted || _leaving) return;

      // Use the widest view supported by the device so the speaker can keep
      // their head, hands, and waist visible during rehearsal.
      try {
        final minimumZoom = await _cameraController!.getMinZoomLevel();
        await _cameraController!.setZoomLevel(minimumZoom);
      } catch (_) {
        // Zoom is optional. Browsers and some laptop cameras do not expose
        // zoom controls, so keep using their default (widest) camera feed.
      }

      if (!mounted) return;
      setState(() {
        _cameraReady = true;
        _cameraStatus = 'Camera ready';
      });
    } catch (_) {
      if (!mounted || _leaving) return;
      setState(() {
        _cameraReady = false;
        _cameraStatus =
            'Camera not detected or unavailable. Close other camera apps, check permission, then retry.';
      });
    }
  }

  Future<void> _retryCamera() async {
    if (_hasStarted || _starting || _leaving) return;
    _cameraPreparationComplete = false;
    final previous = _cameraController;
    _cameraController = null;
    if (previous != null) {
      try {
        await previous.dispose();
      } catch (_) {}
    }
    await _prepareCamera();
    _cameraPreparationComplete = true;
    await _resumeAmbientNoise();
  }

  Future<bool> _prepareVisualLandmarkers({
    required bool pose,
    required bool face,
  }) {
    if (!pose && !face) return Future.value(false);
    if (_postureLandmarkerInitialized) return Future.value(true);
    return _visualPreparation ??= _loadVisualLandmarkers(
      pose: pose,
      face: face,
    ).whenComplete(() => _visualPreparation = null);
  }

  Future<bool> _loadVisualLandmarkers({
    required bool pose,
    required bool face,
  }) async {
    try {
      final landmarker = _postureLandmarker;
      if (landmarker is CameraLandmarkerMonitoring) {
        await (landmarker as CameraLandmarkerMonitoring)
            .configureMonitoring(pose: pose, face: face)
            .timeout(const Duration(seconds: 5));
      }
      await landmarker.initialize().timeout(const Duration(seconds: 5));
      _postureLandmarkerInitialized = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _startPostureAnalysis() async {
    if (!mounted ||
        _ending ||
        _paused ||
        _visualStarting ||
        !_previewInForeground ||
        _postureStreamActive) {
      return;
    }
    final setup = AppStateScope.of(context, listen: false).currentSetup;
    if (!shouldRunPostureAnalysis(
      monitoringEnabled:
          setup?.monitorBodyLanguage == true ||
          setup?.monitorCameraAttention == true,
      rehearsalStarted: _hasStarted,
      cameraReady: _cameraReady,
      cameraEnabled: _cameraEnabled,
    )) {
      return;
    }
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    _visualStarting = true;
    final generation = _postureGeneration;

    try {
      if (!await _prepareVisualLandmarkers(
        pose: setup?.monitorBodyLanguage == true,
        face: setup?.monitorCameraAttention == true,
      )) {
        throw const PostureLandmarkerException(
          'Visual model initialization unavailable.',
        );
      }
      if (!mounted) return;
      if (generation != _postureGeneration ||
          _ending ||
          _paused ||
          !_cameraEnabled ||
          !_previewInForeground) {
        return;
      }
      if (!controller.value.isStreamingImages) {
        await controller.startImageStream(_handlePostureCameraImage);
      }
      if (!mounted || generation != _postureGeneration) {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
        return;
      }
      _postureStreamActive = true;
      _visualInitializationDelay ??= _postureClock.elapsed;
      _faceWatchdog?.cancel();
      _faceWatchdog = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (!mounted || _ending || !_postureStreamActive) return;
        final now = _postureClock.elapsed;
        // A timely captured frame may still be on the worker. Expire the
        // displayed status, but let real capture timestamps decide continuity.
        if (_faceTracker.isExpired(now)) {
          if (!_postureFrameGate.isBusy) _faceTracker.expire(now);
          _faceStatus.value = FaceAttentionState.unavailable;
          _faceWarningController.reset();
          _faceWarning.value = false;
          _faceMissingWarningController.reset();
          _faceMissingWarning.value = null;
        }
        if (_postureTracker.isExpired(now)) {
          if (!_postureFrameGate.isBusy) _postureTracker.expire(now);
          _posture = 'Position yourself';
          _postureStatus.value = _posture;
          _resetPostureWarning();
          _cameraFramingStatus.value = CameraFramingState.unavailable;
          _framingWarning.value = null;
          if (!_postureFrameGate.isBusy) {
            _cameraFramingTracker.reset();
            _framingSummary.interrupt();
            _framingWarningController.reset();
          }
        }
      });
      _postureDiagnostics.start();
      if (kDebugMode) {
        _postureDiagnosticsTimer?.cancel();
        _postureDiagnosticsTimer = Timer.periodic(
          const Duration(seconds: 5),
          (_) => debugPrint(
            _postureDiagnostics.summary(
              skippedFrames: _postureFrameGate.skippedFrames,
            ),
          ),
        );
      }
    } catch (error) {
      debugPrint('Posture analysis unavailable: $error');
      if (!mounted) return;
      _postureStreamActive = false;
      _posture = 'Unavailable';
      _postureStatus.value = _posture;
      _interruptFaceAnalysis();
    } finally {
      _visualStarting = false;
      if (mounted &&
          !_ending &&
          !_paused &&
          _previewInForeground &&
          _cameraEnabled &&
          generation != _postureGeneration) {
        unawaited(_startPostureAnalysis());
      }
    }
  }

  Future<void> _stopPostureAnalysis({bool closeLandmarker = false}) async {
    _postureGeneration++;
    _postureStreamActive = false;
    // Recheck each task on resume, including a task that previously failed
    // initialization. Native initialization is idempotent for loaded models.
    _postureLandmarkerInitialized = false;
    _faceWatchdog?.cancel();
    _faceWatchdog = null;
    _interruptFaceAnalysis();
    _interruptPoseAnalysis();
    if (kDebugMode && _postureDiagnostics.processedFrames > 0) {
      debugPrint(
        _postureDiagnostics.summary(
          skippedFrames: _postureFrameGate.skippedFrames,
        ),
      );
    }
    _skippedVisualFrames += _postureFrameGate.skippedFrames;
    _postureFrameGate.reset();
    _postureDiagnostics.reset();
    _postureDiagnosticsTimer?.cancel();
    _postureDiagnosticsTimer = null;
    final controller = _cameraController;
    if (controller?.value.isStreamingImages == true) {
      try {
        await controller!.stopImageStream();
      } catch (_) {
        // Camera cleanup is best-effort and must never block the rehearsal.
      }
    }
    // Configuration may have loaded Face even when Pose initialization failed.
    if (closeLandmarker) {
      try {
        await _visualPreparation;
        await _postureLandmarker.close().timeout(const Duration(seconds: 3));
      } catch (_) {
        // Native cleanup is best-effort.
      }
      _postureLandmarkerInitialized = false;
    }
  }

  void _resetPostureSession() {
    _speechAudioIncomplete = false;
    _noticePendingResume = false;
    _invalidPoseSamples = 0;
    _invalidFaceSamples = 0;
    _skippedVisualFrames = 0;
    _visualInitializationDelay = null;
    _visualCoverageDiagnostics.reset();
    _faceTracker.reset();
    _faceWarningController.reset();
    _faceStatus.value = FaceAttentionState.unavailable;
    _faceWarning.value = false;
    _postureTracker.reset();
    _cameraFramingTracker.reset();
    _framingSummary.reset();
    _framingWarningController.reset();
    _framingWarning.value = null;
    _faceMissingWarningController.reset();
    _faceMissingWarning.value = null;
    _postureWarningController.reset();
    _postureFrameGate.reset();
    _postureDiagnostics.reset();
    _cameraFramingStatus.value = CameraFramingState.unavailable;
    _postureWarning.value = null;
    _posture = 'Position yourself';
    _postureStatus.value = _posture;
  }

  void _resetPostureWarning() {
    final update = _postureWarningController.reset();
    if (update.changed || _postureWarning.value != null) {
      _postureWarning.value = null;
    }
  }

  void _handlePostureCameraImage(CameraImage image) {
    if (!_postureStreamActive || _paused || _ending || !_cameraEnabled) {
      return;
    }
    final capturedAt = _postureClock.elapsed;
    if (!_postureFrameGate.tryAcquire(capturedAt)) return;
    final generation = _postureGeneration;
    unawaited(_analyzePostureFrame(image, generation, capturedAt));
  }

  void _interruptFaceAnalysis() {
    _faceTracker.interrupt();
    _faceMissingWarningController.reset();
    _faceMissingWarning.value = null;
    _faceWarningController.reset();
    _faceStatus.value = FaceAttentionState.unavailable;
    _faceWarning.value = false;
  }

  void _interruptPoseAnalysis() {
    _postureTracker.interrupt();
    _posture = 'Position yourself';
    _postureStatus.value = _posture;
    _resetPostureWarning();
    _cameraFramingTracker.reset();
    _framingSummary.interrupt();
    _cameraFramingStatus.value = CameraFramingState.unavailable;
    _framingWarningController.reset();
    _framingWarning.value = null;
  }

  Future<void> _analyzePostureFrame(
    CameraImage image,
    int generation,
    Duration sampleTime,
  ) async {
    try {
      final controller = _cameraController;
      if (controller == null) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final timestamp = now <= _lastNativeFrameTimestamp
          ? _lastNativeFrameTimestamp + 1
          : now;
      _lastNativeFrameTimestamp = timestamp;
      final result = await _postureLandmarker
          .analyze(
            image: image,
            rotationDegrees: cameraImageRotationDegrees(
              controller.description,
              controller.value.deviceOrientation,
            ),
            mirrorHorizontally:
                controller.description.lensDirection ==
                CameraLensDirection.front,
            timestampMilliseconds: timestamp,
            maximumInferenceDimension:
                widget.posturePerformanceConfig.maximumInferenceDimension,
          )
          .timeout(const Duration(seconds: 3));
      if (!mounted ||
          generation != _postureGeneration ||
          !_postureStreamActive ||
          _paused ||
          !_cameraEnabled ||
          !_previewInForeground ||
          _ending) {
        return;
      }
      _postureDiagnostics.recordProcessed(
        processingDuration: result.processingDuration,
        conversionDuration: result.conversionDuration,
        inferenceDuration: result.inferenceDuration,
      );
      final setup = AppStateScope.of(context, listen: false).currentSetup!;
      final receivedAt = _postureClock.elapsed;
      _visualCoverageDiagnostics.recordTiming(
        result.poseInferenceDuration,
        result.faceInferenceDuration,
        poseRan: setup.monitorBodyLanguage && !result.nativeBusy,
        faceRan: setup.monitorCameraAttention && !result.nativeBusy,
      );
      if (result.nativeBusy) _visualCoverageDiagnostics.nativeBusy++;
      if (setup.monitorCameraAttention) {
        final fresh = isFreshVisualSample(
          capturedAt: sampleTime,
          receivedAt: receivedAt,
          maximumAge: _faceTracker.thresholds.maximumSampleGap,
        );
        final faceValid =
            const HeadOrientationAnalyzer().analyze(result.face) != null;
        _visualCoverageDiagnostics.recordFace(
          !fresh
              ? VisualSampleQuality.stale
              : result.faceError || result.nativeBusy
              ? VisualSampleQuality.nativeError
              : result.face == null
              ? VisualSampleQuality.missing
              : !faceValid
              ? VisualSampleQuality.invalidLandmarks
              : VisualSampleQuality.valid,
        );
        final faceState = _faceTracker.addFrame(
          fresh ? result.face : null,
          sampleTime,
        );
        if (kDebugMode && (!fresh || !faceValid)) {
          _invalidFaceSamples++;
        }
        _faceStatus.value = faceState;
        _faceMissingWarning.value = _faceMissingWarningController
            .update(
              faceState == FaceAttentionState.unavailable
                  ? PostureWarningSignal.unavailable
                  : PostureWarningSignal.good,
              sampleTime,
            )
            .warning;
        _faceWarning.value = _faceWarningController.update(
          faceState,
          sampleTime,
          liveAlertsEnabled: setup.enableLiveFeedback,
        );
      }
      if (!setup.monitorBodyLanguage) return;
      final freshPose = isFreshVisualSample(
        capturedAt: sampleTime,
        receivedAt: receivedAt,
        maximumAge: _postureTracker.thresholds.maximumSampleGap,
      );
      final landmarks = freshPose ? result.landmarks : null;
      final frameClassification = _postureTracker.analyzer
          .analyze(landmarks)
          .classification;
      if (kDebugMode &&
          frameClassification == PostureFrameClassification.invalid) {
        _invalidPoseSamples++;
      }
      _visualCoverageDiagnostics.recordPose(
        !freshPose
            ? VisualSampleQuality.stale
            : result.poseError || result.nativeBusy
            ? VisualSampleQuality.nativeError
            : landmarks == null
            ? VisualSampleQuality.missing
            : frameClassification == PostureFrameClassification.invalid
            ? VisualSampleQuality.invalidLandmarks
            : VisualSampleQuality.valid,
      );
      final status = _postureTracker.addFrame(landmarks, sampleTime);
      final label = switch (status) {
        PostureDisplayStatus.good => 'Good',
        PostureDisplayStatus.adjust => 'Adjust',
        PostureDisplayStatus.positionYourself => 'Position yourself',
      };
      if (_posture != label) {
        _posture = label;
        _postureStatus.value = label;
      }
      final warningSignal =
          frameClassification == PostureFrameClassification.invalid
          ? PostureWarningSignal.unavailable
          : status == PostureDisplayStatus.adjust
          ? PostureWarningSignal.adjust
          : PostureWarningSignal.good;
      final warningUpdate = _postureWarningController.update(
        warningSignal,
        sampleTime,
      );
      if (warningUpdate.changed) {
        _postureWarning.value = warningUpdate.warning;
      }

      final framing = _cameraFramingTracker.update(landmarks).state;
      _framingSummary.addFrame(framing, sampleTime);
      _framingWarning.value = _framingWarningController.update(
        framing,
        sampleTime,
      );
      if (_cameraFramingStatus.value != framing) {
        _cameraFramingStatus.value = framing;
      }
    } catch (_) {
      // A dropped/invalid frame is not bad posture. Keep the rehearsal alive
      // and let subsequent camera frames recover. Avoid frame-loop log spam.
      if (mounted && generation == _postureGeneration) {
        _visualCoverageDiagnostics.transportFailures++;
        _interruptFaceAnalysis();
        _interruptPoseAnalysis();
      }
    } finally {
      if (generation == _postureGeneration) _postureFrameGate.complete();
    }
  }

  Future<void> _toggleMicrophone() async {
    if (!_hasStarted || _restarting || _ending || _changingMicrophone) return;
    setState(() => _changingMicrophone = true);
    try {
      await _audioStartFuture;
      if (!mounted || _ending || !_hasStarted || _restarting) return;
      if (_microphoneEnabled && _audioRecorder.hasStarted) {
        // Keep capturing until explicit confirmation. Never pause the clock
        // or audio merely because the student opened this dialog.
        final route = DialogRoute<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            scrollable: true,
            title: const Text('Mute microphone?'),
            content: const Text(
              'The timer will continue. Muting makes this recording incomplete. '
              'Pace, filler and overall scores will be unavailable, even after unmuting. '
              'Use Restart for a complete recording.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Keep recording'),
              ),
              FilledButton(
                key: const Key('confirm_mute'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Mute'),
              ),
            ],
          ),
        );
        _muteWarning = route;
        final confirmed = await Navigator.of(context).push(route);
        _muteWarning = null;
        if (!mounted ||
            confirmed != true ||
            _ending ||
            _restarting ||
            !_hasStarted) {
          return;
        }
      }
      await _changeMicrophone();
    } finally {
      if (mounted) setState(() => _changingMicrophone = false);
    }
  }

  Future<void> _changeMicrophone() async {
    if (!_audioRecorder.hasStarted) {
      _audioStartFuture = _startAudioRecording();
      await _audioStartFuture;
      return;
    }
    try {
      if (_microphoneEnabled) {
        await _audioRecorder.pause();
        _speechAudioIncomplete = true;
        if (mounted) _microphoneLevel.value = 0;
      } else {
        await _audioRecorder.resume();
      }
      if (mounted) {
        setState(() {
          _microphoneEnabled = !_microphoneEnabled;
          _recording = _microphoneEnabled;
          if (!_microphoneEnabled) {
            _livePaceLabel = null;
            _livePaceWpm = null;
            _lastLivePaceUpdateSeconds = null;
            _performanceAlertTimer?.cancel();
            _performanceAlert = null;
          }
        });
      }
    } catch (_) {
      _showAlert(
        'Unable to change the microphone state.',
        errorRed,
        icon: Icons.mic_off_rounded,
      );
    }
  }

  Future<void> _confirmRestart() async {
    if (!_hasStarted ||
        _restarting ||
        _ending ||
        _changingMicrophone ||
        _paused) {
      return;
    }
    setState(() {
      _restarting = true;
      _paused = true;
    });
    var resumeRecording = false;
    try {
      await _audioStartFuture;
      if (!mounted) return;
      // Keep recorded audio and rehearsal time aligned during confirmation.
      if (_microphoneEnabled && _audioRecorder.hasStarted) {
        await _audioRecorder.pause();
        resumeRecording = true;
      }
      _postureClock.stop();
      await _stopPostureAnalysis();
      if (!mounted) return;
      _microphoneLevel.value = 0;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Restart Session'),
          content: const Text(
            'Are you sure you want to restart? Your current progress will be lost.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: const Key('confirm_restart_session'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Restart'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      resumeRecording = false;
      // Track the whole operation so disposal also waits for stop/start.
      _audioStartFuture = _restartRehearsal().catchError((Object _) {
        if (!mounted) return;
        const message = 'Unable to restart the microphone. Please try again.';
        setState(() {
          _recording = false;
          _audioRecordingError = message;
        });
        _showAlert(message, errorRed, icon: Icons.mic_off_rounded);
      });
      await _audioStartFuture;
    } catch (_) {
      if (mounted) {
        _showAlert(
          'Unable to restart the microphone. Please try again.',
          errorRed,
          icon: Icons.mic_off_rounded,
        );
      }
    } finally {
      if (resumeRecording && mounted && _audioRecorder.hasStarted) {
        try {
          await _audioRecorder.resume();
          _postureClock.start();
        } catch (_) {
          if (mounted) {
            _showAlert(
              'Unable to resume the microphone. Please try again.',
              errorRed,
              icon: Icons.mic_off_rounded,
            );
          }
        }
      }
      if (mounted &&
          !resumeRecording &&
          _audioRecorder.hasStarted &&
          !_postureClock.isRunning) {
        _postureClock.start();
      }
      if (mounted) {
        setState(() {
          _restarting = false;
          _paused = false;
        });
        if (_hasStarted && !_postureStreamActive) {
          unawaited(_startPostureAnalysis());
        }
      }
    }
  }

  Future<void> _restartRehearsal() async {
    await _stopPostureAnalysis();
    _resetPostureSession();
    _microphoneLevel.value = 0;
    await _cancelMicrophoneLevelUpdates();
    await _audioRecorder.discard();
    await _stopLiveFillerFeedback();
    if (!mounted) return;
    _alertTimer?.cancel();
    _performanceAlertTimer?.cancel();
    setState(() {
      _elapsedSeconds = 0;
      _gestureCounts.clear();
      _livePaceLabel = null;
      _livePaceWpm = null;
      _lastLivePaceUpdateSeconds = null;
      _thirtySecondWarningShown = false;
      _alert = null;
      _performanceAlert = null;
      _recording = false;
    });
    await _startAudioRecording();
    if (!mounted) return;
    if (!_audioRecorder.hasStarted) {
      _timer?.cancel();
      _postureClock.stop();
      setState(() {
        _hasStarted = false;
        _recording = false;
      });
      unawaited(_resumeAmbientNoise());
      return;
    }
    unawaited(_startPostureAnalysis());
    // Give the new attempt a full first second, independent of the old timer.
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _handleTimerTick(),
    );
  }

  Future<void> _toggleCamera() async {
    final controller = _cameraController;
    if (!_cameraReady ||
        controller == null ||
        !controller.value.isInitialized) {
      _showAlert('Camera is not ready yet.', warningOrange);
      return;
    }

    try {
      if (_cameraEnabled) {
        await _stopPostureAnalysis();
        await controller.pausePreview();
      } else {
        await controller.resumePreview();
      }
      if (mounted) {
        setState(() => _cameraEnabled = !_cameraEnabled);
        if (_cameraEnabled) unawaited(_startPostureAnalysis());
      }
    } on CameraException {
      _showAlert('Unable to change the camera state.', errorRed);
    }
  }

  Future<void> _confirmEnd() async {
    if (!_hasStarted) {
      _leavePreview();
      return;
    }
    if (_ending ||
        _restarting ||
        _changingMicrophone ||
        _paused ||
        _endDialogOpen) {
      return;
    }
    _endDialogOpen = true;
    final shouldEnd = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('End rehearsal?'),
        content: const Text('Are you sure you want to end this rehearsal?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continue Rehearsal'),
          ),
          FilledButton(
            key: const Key('confirm_end_session'),
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: errorRed),
            child: const Text('End Session'),
          ),
        ],
      ),
    );
    _endDialogOpen = false;
    if (!mounted) return;
    if (shouldEnd != true) return;
    await _finishRehearsal();
  }

  Future<void> _finishRehearsal() async {
    if (!_hasStarted || _ending) return;
    setState(() => _ending = true);
    // The duration limit may be reached while the mute prompt is open.
    final prompt = _muteWarning;
    if (prompt != null && prompt.isActive) {
      prompt.navigator?.removeRoute(prompt);
    }
    // Releasing the platform wake lock must not delay report generation.
    unawaited(_disableScreenAwake());
    _microphoneLevel.value = 0;
    _timer?.cancel();
    _postureClock.stop();
    // Round up to whole seconds because Hive stores session duration as int.
    // This bounds persistence rounding to less than one second and ensures
    // valid subsecond visual intervals cannot exceed the stored duration.
    final elapsedMicros = _postureClock.elapsed.inMicroseconds;
    final durationSeconds =
        (elapsedMicros + Duration.microsecondsPerSecond - 1) ~/
        Duration.microsecondsPerSecond;
    final actualDuration = Duration(seconds: durationSeconds);
    final audioStop = _audioRecorder.stop().then(
      (path) => (path: path, failed: false),
      onError: (Object _) => (path: null as String?, failed: true),
    );
    if (kDebugMode) {
      debugPrint(
        'Rehearsal recording stop requested at ${actualDuration.inSeconds}s',
      );
    }
    await _stopPostureAnalysis(closeLandmarker: true);
    final postureSummary = _postureTracker.summary;
    final posturePercentage = postureSummary.acceptablePercentage;
    final postureScore = posturePercentage?.round();
    final faceSummary = _faceTracker.summary;
    if (kDebugMode) {
      final micros = _postureClock.elapsed.inMicroseconds;
      String coverage(Duration value) => micros <= 0
          ? 'unavailable'
          : '${(value.inMicroseconds * 100 / micros).toStringAsFixed(1)}%';
      debugPrint(
        'Rehearsal diagnostics: elapsed ${_postureClock.elapsed.inMilliseconds}ms; '
        'valid pose ${postureSummary.validDuration.inMilliseconds}ms (${coverage(postureSummary.validDuration)}); '
        'valid face ${faceSummary.validDuration.inMilliseconds}ms (${coverage(faceSummary.validDuration)}); '
        'invalid pose $_invalidPoseSamples; invalid face $_invalidFaceSamples; '
        'skipped frames $_skippedVisualFrames; visual initialization ${_visualInitializationDelay?.inMilliseconds ?? -1}ms',
      );
      debugPrint(_visualCoverageDiagnostics.summary());
    }
    if (mounted) setState(() => _transcribing = true);
    if (_cameraController?.value.isRecordingVideo == true) {
      try {
        await _cameraController!.stopVideoRecording();
      } catch (_) {
        // Ignore stop errors during cleanup.
      }
    }
    if (!mounted) return;
    final state = AppStateScope.of(context, listen: false);
    final setup = state.currentSetup!;
    String? audioPath;
    String? transcript;
    String? transcriptionError;
    try {
      await _audioStartFuture;
      final stopped = await audioStop;
      if (stopped.failed) {
        throw const AudioRecordingException(
          'SpeakSync could not finish the microphone recording.',
        );
      }
      audioPath = stopped.path;
      await _stopLiveFillerFeedback();
      if (audioPath == null || audioPath.trim().isEmpty) {
        throw AudioRecordingException(
          _audioRecordingError ?? 'No rehearsal audio was recorded.',
        );
      }
      if (!await _checkInternet()) {
        throw const TranscriptionException(
          TranscriptionFailureType.noInternet,
          'No internet connection was available for transcription.',
        );
      }
      final recognized = SpeechTranscript.clean(
        await _transcriptionService.transcribe(audioPath),
      );
      if (SpeakingPace.fromTranscript(recognized, actualDuration).totalWords ==
          0) {
        throw const TranscriptionException(
          TranscriptionFailureType.emptyTranscript,
          'No speech was detected in the rehearsal audio.',
        );
      }
      transcript = recognized;
    } on AudioRecordingException catch (error) {
      transcriptionError =
          '${error.message} Check microphone access and close other recording apps before starting a new rehearsal.';
    } on TranscriptionException catch (error) {
      transcriptionError = transcriptionRecoveryMessage(error);
    } catch (_) {
      transcriptionError =
          'Transcription failed. Check your connection before starting a new rehearsal.';
    } finally {
      await _stopLiveFillerFeedback();
      await _audioRecorder.deleteTemporaryFile(audioPath);
    }
    if (!mounted) return;
    final referenceScript = setup.speechContent?.trim();
    final shouldCompareScript =
        (setup.speechType == 'Prepared' || setup.speechType == 'Persuasive') &&
        referenceScript != null &&
        referenceScript.isNotEmpty;
    ScriptComparisonResult? comparison;
    if (shouldCompareScript) {
      try {
        comparison = await compute(
          ScriptComparisonService.compareInput,
          <String, String?>{
            'reference': referenceScript,
            'transcript': transcript,
          },
        );
      } catch (_) {
        comparison = const ScriptComparisonResult(
          status: 'failed',
          totalReferenceWords: 0,
          matchedReferenceWords: 0,
        );
      }
    }
    if (!mounted) return;
    final finalPace = SpeakingPace.fromTranscript(transcript, actualDuration);
    final proportionalPaceScore = setup.monitorPace && !_speechAudioIncomplete
        ? PerformanceScoring.proportionalPaceScore(finalPace.wordsPerMinute)
        : null;
    final finalFillers = FillerAnalysis.fromTranscript(
      transcript,
      actualDuration,
    );
    final numericalFillerScore = PerformanceScoring.finalFillerScore(
      finalFillers,
      actualDuration,
      enabled: setup.monitorFillers && !_speechAudioIncomplete,
    );
    final postureAcceptableMicros = setup.monitorBodyLanguage
        ? postureSummary.acceptableDuration.inMicroseconds
        : null;
    final postureValidMicros = setup.monitorBodyLanguage
        ? postureSummary.validDuration.inMicroseconds
        : null;
    final cameraFacingMicros = setup.monitorCameraAttention
        ? faceSummary.facingDuration.inMicroseconds
        : null;
    final cameraValidMicros = setup.monitorCameraAttention
        ? faceSummary.validDuration.inMicroseconds
        : null;
    final overallPreview = PerformanceScoring.evaluate(
      pace: finalPace,
      fillers: finalFillers,
      sessionDuration: actualDuration,
      monitorPace: setup.monitorPace,
      monitorFillers: setup.monitorFillers,
      monitorPosture: setup.monitorBodyLanguage,
      monitorCameraFacing: setup.monitorCameraAttention,
      isDemo: false,
      speechAudioIncomplete: _speechAudioIncomplete,
      proportionalPaceScore: proportionalPaceScore,
      paceScoringPolicyId: proportionalPaceScore == null
          ? null
          : PerformanceScoringPolicy.currentId,
      numericalFillerScore: numericalFillerScore,
      fillerScoringPolicyId: numericalFillerScore == null
          ? null
          : PerformanceScoringPolicy.fillerId,
      storedFillerCounts: finalFillers.counts,
      posturePercentage: postureScore,
      goodPostureSeconds: postureScore == null
          ? null
          : postureSummary.acceptableDuration.inSeconds,
      validPostureSeconds: postureSummary.validDuration.inSeconds,
      cameraFacingPercentage: setup.monitorCameraAttention
          ? faceSummary.percentage?.round()
          : null,
      cameraFacingSeconds:
          setup.monitorCameraAttention && faceSummary.percentage != null
          ? faceSummary.facingDuration.inSeconds
          : null,
      validFaceMilliseconds: setup.monitorCameraAttention
          ? faceSummary.validDuration.inMilliseconds
          : null,
      postureAcceptableMicroseconds: postureAcceptableMicros,
      postureValidMicroseconds: postureValidMicros,
      cameraFacingMicroseconds: cameraFacingMicros,
      cameraValidMicroseconds: cameraValidMicros,
    );
    final numericalOverallScore = overallPreview.candidateOverall;
    final session = PracticeSession(
      id: 'session-${DateTime.now().microsecondsSinceEpoch}',
      ownerUserId: state.activeUserId,
      title: setup.speechTitle,
      speechType: setup.speechType,
      languageMode: setup.languageMode,
      dateTime: DateTime.now(),
      duration: actualDuration,
      monitorPace: setup.monitorPace,
      monitorFillers: setup.monitorFillers,
      monitorBodyLanguage: setup.monitorBodyLanguage,
      monitorCameraAttention: setup.monitorCameraAttention,
      cameraFramingMilliseconds: setup.monitorBodyLanguage
          ? _framingSummary.milliseconds
          : null,
      overallScore: null,
      speechAudioIncomplete: _speechAudioIncomplete,
      numericalOverallScore: numericalOverallScore,
      overallScoringPolicyId: numericalOverallScore == null
          ? null
          : PerformanceScoringPolicy.overallId,
      postureAcceptableMicroseconds: postureAcceptableMicros,
      postureValidMicroseconds: postureValidMicros,
      cameraFacingMicroseconds: cameraFacingMicros,
      cameraValidMicroseconds: cameraValidMicros,
      paceScore: null,
      proportionalPaceScore: proportionalPaceScore,
      paceScoringPolicyId: proportionalPaceScore == null
          ? null
          : PerformanceScoringPolicy.currentId,
      fillerScore: null,
      numericalFillerScore: numericalFillerScore,
      fillerScoringPolicyId: numericalFillerScore == null
          ? null
          : PerformanceScoringPolicy.fillerId,
      postureScore: postureScore,
      goodPostureSeconds: postureScore == null
          ? null
          : postureSummary.acceptableDuration.inSeconds,
      validPostureSeconds: postureSummary.validDuration.inSeconds,
      attentionScore: setup.monitorCameraAttention
          ? faceSummary.percentage?.round()
          : null,
      cameraFacingSeconds:
          setup.monitorCameraAttention && faceSummary.percentage != null
          ? faceSummary.facingDuration.inSeconds
          : null,
      validFaceAnalysisMilliseconds: setup.monitorCameraAttention
          ? faceSummary.validDuration.inMilliseconds
          : null,
      fillerCounts: finalFillers.counts,
      // UI/storage derive coaching from final measured data, not prototype scores.
      coachingTips: const [],
      textTranscript: transcript,
      referenceScript: shouldCompareScript ? referenceScript : null,
      referenceDocumentName: shouldCompareScript
          ? setup.referenceDocumentName
          : null,
      omittedScriptPortions: comparison?.omittedPortions ?? const [],
      addedTranscriptPortions: comparison?.addedPortions ?? const [],
      differentlyDeliveredPortions:
          comparison?.differentlyDeliveredPortions ?? const [],
      totalScriptWords: comparison?.totalReferenceWords,
      matchedScriptWords: comparison?.matchedReferenceWords,
      scriptComparisonStatus: comparison?.status,
      gestureCounts: Map.unmodifiable(_gestureCounts),
      isPrototypeData: false,
    );
    state.setCurrentReport(session);
    if (!mounted) return;
    // A completed attempt must not return to its stale device-check, preview
    // or setup pages when the student presses Back from the report.
    final rehearsalRoute = ModalRoute.of(context);
    Navigator.of(context).pushAndRemoveUntil(
      _practiceReadinessRoute(
        context,
        (_) => AnalyzingScreen(transcriptionErrorMessage: transcriptionError),
      ),
      (route) => route.isFirst && route != rehearsalRoute,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _alertTimer?.cancel();
    _performanceAlertTimer?.cancel();
    _countdownTimer?.cancel();
    _readyFocus.dispose();
    _cancelFocus.dispose();
    _micFocus.dispose();
    _readinessLifecycle?.dispose();
    _noiseRefreshTimer?.cancel();
    _levelSubscription?.cancel();
    _microphoneLevel.dispose();
    _postureClock.stop();
    unawaited(_disposeCameraAndPosture());
    unawaited(_ambientNoise.dispose());
    unawaited(_stopLiveFillerFeedback());
    unawaited(_disableScreenAwake());
    unawaited(_disposeAudioRecorder());
    _transcriptionService.dispose();
    super.dispose();
  }

  Future<void> _disposeAudioRecorder() async {
    await _audioStartFuture;
    if (_audioRecorder.hasStarted) await _audioRecorder.cancel();
    await _audioRecorder.dispose();
  }

  Future<void> _disposeCameraAndPosture() async {
    await _stopPostureAnalysis(closeLandmarker: true);
    await _cameraController?.dispose();
    _postureStatus.dispose();
    _cameraFramingStatus.dispose();
    _postureWarning.dispose();
    _framingWarning.dispose();
    _faceMissingWarning.dispose();
    _faceStatus.dispose();
    _faceWarning.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    // Cover the bottom controls as well as the camera app bar. Popping the
    // route restores the underlying screen's light system-bar annotation.
    value: darkSystemBars,
    child: _buildCameraStage(context),
  );

  Widget _buildCameraStage(BuildContext context) {
    final setup = AppStateScope.of(context).currentSetup!;
    final displayedSeconds = _remainingSeconds;
    final minutes = (displayedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (displayedSeconds % 60).toString().padLeft(2, '0');
    final livePaceEnabled = setup.enableLiveFeedback && setup.monitorPace;
    final transcriptionConfigured =
        AppConfig.hasTranscriptionKey ||
        widget.liveTranscriptionService != null;
    final paceValue = !setup.monitorPace
        ? 'Off'
        : livePaceEnabled
        ? (!_microphoneEnabled
              ? 'Mic off'
              : !transcriptionConfigured || _audioRecordingError != null
              ? 'Unavailable'
              : _livePaceLabel == null
              ? 'Listening...'
              : 'Pace: $_livePaceLabel')
        : 'After session';
    final paceIsGood = livePaceEnabled
        ? _livePaceLabel == null || _livePaceLabel == 'Target'
        : false;
    final paceDescription = livePaceEnabled
        ? (!_microphoneEnabled
              ? 'Microphone muted'
              : !transcriptionConfigured
              ? 'Speech transcription is not configured'
              : _audioRecordingError != null
              ? 'Microphone recording unavailable'
              : _livePaceWpm == null
              ? 'Analyzing recent speech'
              : '${_livePaceWpm!.toStringAsFixed(0)} WPM recent average')
        : 'Live pace is off; final WPM uses your full transcript';
    const interruptionNotice =
        'Recording Incomplete · Restart for a complete recording.';
    final screen = MediaQuery.sizeOf(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18.2;
    final shortViewport = screen.height <= 360 && largeText;
    final processing = _ending || _transcribing;
    final covered = _countdown != null || processing;
    // Keep the preview mounted while isolating all three Scaffold slots.
    // A painted scrim alone does not block keyboard or accessibility actions.
    Widget background(Widget child) => ExcludeFocus(
      excluding: covered,
      child: ExcludeSemantics(
        excluding: covered,
        child: AbsorbPointer(absorbing: covered, child: child),
      ),
    );

    return PopScope(
      canPop: !_hasStarted,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _leaving = true;
          _countdownTimer?.cancel();
          return;
        }
        if (!didPop) _confirmEnd();
      },
      child: Scaffold(
        backgroundColor: navy,
        appBar: AppBar(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          systemOverlayStyle: darkSystemBars,
          toolbarHeight: MediaQuery.textScalerOf(context).scale(1) > 1.3
              ? 80
              : 64,
          automaticallyImplyLeading: false,
          leading: !_hasStarted
              ? background(
                  IconButton(
                    key: const Key('leave_readiness'),
                    tooltip: 'Back to device check',
                    onPressed: _leavePreview,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                )
              : null,
          title: background(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _hasStarted ? 'Rehearsal' : 'Camera Preview',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF9EB1C7),
                  ),
                ),
                Text(
                  setup.speechTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (_hasStarted)
              background(
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 116),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .09),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _targetDurationSeconds == null
                                  ? 'Elapsed'
                                  : 'Time left',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                            Text(
                              '$minutes:$seconds',
                              key: const Key('rehearsal_timer'),
                              style: const TextStyle(
                                color: cyanAccent,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: !_hasStarted
            ? null
            : background(
                Material(
                  color: navy,
                  child: SafeArea(
                    top: false,
                    child: Align(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final media = _MediaControls(
                                microphoneFocus: _micFocus,
                                microphoneEnabled: _microphoneEnabled,
                                cameraEnabled: _cameraEnabled,
                                onMicrophonePressed:
                                    _changingMicrophone ||
                                        _ending ||
                                        _restarting
                                    ? null
                                    : _toggleMicrophone,
                                onCameraPressed: _ending || _restarting
                                    ? null
                                    : _toggleCamera,
                              );
                              // Keep the fixed controls from consuming the space
                              // needed for the recording-interruption instruction.
                              final compact =
                                  largeText && constraints.maxWidth < 560;
                              final actions = Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      key: const Key('restart_session'),
                                      style: OutlinedButton.styleFrom(
                                        padding: compact
                                            ? const EdgeInsets.symmetric(
                                                horizontal: 4,
                                                vertical: 6,
                                              )
                                            : null,
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(
                                          color: Color(0xFF57718C),
                                        ),
                                      ),
                                      onPressed:
                                          _restarting ||
                                              _ending ||
                                              _changingMicrophone
                                          ? null
                                          : _confirmRestart,
                                      icon: compact
                                          ? null
                                          : const Icon(Icons.refresh_rounded),
                                      label: Text(
                                        _restarting
                                            ? 'Restarting...'
                                            : 'Restart',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: FilledButton.icon(
                                      key: const Key('end_session'),
                                      style: FilledButton.styleFrom(
                                        padding: compact
                                            ? const EdgeInsets.symmetric(
                                                horizontal: 4,
                                                vertical: 6,
                                              )
                                            : null,
                                        backgroundColor: errorRed,
                                      ),
                                      onPressed:
                                          _restarting ||
                                              _ending ||
                                              _changingMicrophone
                                          ? null
                                          : _confirmEnd,
                                      icon: compact
                                          ? null
                                          : const Icon(Icons.stop_rounded),
                                      label: const Text('End Session'),
                                    ),
                                  ),
                                ],
                              );
                              return (constraints.maxWidth >= 560 &&
                                          !largeText) ||
                                      (constraints.maxWidth >= 460 &&
                                          shortViewport)
                                  ? Row(
                                      children: [
                                        media,
                                        const SizedBox(width: 16),
                                        Expanded(child: actions),
                                      ],
                                    )
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        media,
                                        const SizedBox(height: 6),
                                        actions,
                                      ],
                                    );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        body: Stack(
          children: [
            background(
              Column(
                children: [
                  if (_hasStarted &&
                      _speechAudioIncomplete &&
                      !_noticePendingResume)
                    Semantics(
                      // A stable live region exists only from the first interruption
                      // until restart. Frame updates do not change its label.
                      container: true,
                      liveRegion: true,
                      excludeSemantics: true,
                      label: interruptionNotice,
                      child: Material(
                        color: const Color(0xFF603300),
                        child: SafeArea(
                          top: false,
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    shortViewport
                                        ? 'Incomplete audio. Restart.'
                                        : interruptionNotice,
                                    key: const Key(
                                      'recording_incomplete_status',
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: SafeArea(
                      child: LayoutBuilder(
                        builder: (context, viewport) {
                          final aspectRatio =
                              MediaQuery.orientationOf(context) ==
                                  Orientation.landscape
                              ? 16 / 9
                              : 9 / 16;
                          // Fit the preview above the fixed controls when there is room.
                          // Very short viewports remain scrollable to preserve legibility.
                          final previewWidth = _hasStarted
                              ? ((viewport.maxHeight - 68).clamp(
                                          220.0,
                                          double.infinity,
                                        ) *
                                        aspectRatio)
                                    .clamp(200.0, _cameraFrameWidth(context))
                                    .toDouble()
                              : _cameraFrameWidth(context);
                          return SingleChildScrollView(
                            child: PageFrame(
                              maxWidth: 760,
                              child: Column(
                                children: [
                                  Center(
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: previewWidth,
                                      ),
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        alignment: Alignment.bottomCenter,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 28,
                                            ),
                                            child: _CameraStage(
                                              controller: _cameraController,
                                              cameraReady: _cameraReady,
                                              cameraEnabled: _cameraEnabled,
                                              cameraStatus: _cameraStatus,
                                              recording:
                                                  _hasStarted &&
                                                  _recording &&
                                                  !_restarting &&
                                                  !_ending,
                                              showFramingGuide:
                                                  !_hasStarted ||
                                                  setup.monitorBodyLanguage,
                                              feedback: LiveFeedbackOverlay(
                                                enabled:
                                                    !_ending &&
                                                    !_paused &&
                                                    !_restarting &&
                                                    (!_hasStarted ||
                                                        setup
                                                            .enableLiveFeedback),
                                                visualEnabled:
                                                    _hasStarted &&
                                                    _cameraEnabled,
                                                monitorBodyLanguage:
                                                    setup.monitorBodyLanguage,
                                                monitorCameraAttention: setup
                                                    .monitorCameraAttention,
                                                faceWarning: _faceWarning,
                                                faceMissingWarning:
                                                    _faceMissingWarning,
                                                postureWarning: _postureWarning,
                                                framingWarning: _framingWarning,
                                                systemMessage: _alert,
                                                systemColor: _alertColor,
                                                systemIcon: _alertIcon,
                                                temporaryMessage:
                                                    _performanceAlert,
                                                temporaryColor: warningOrange,
                                                temporaryIcon: Icons
                                                    .chat_bubble_outline_rounded,
                                              ),
                                            ),
                                          ),
                                          if (_hasStarted)
                                            Positioned(
                                              left: 12,
                                              right: 12,
                                              bottom: 48,
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: ValueListenableBuilder<double>(
                                                    valueListenable:
                                                        _microphoneLevel,
                                                    builder:
                                                        (
                                                          context,
                                                          level,
                                                          child,
                                                        ) => _MicrophoneLevelIndicator(
                                                          enabled:
                                                              _microphoneEnabled &&
                                                              _audioRecorder
                                                                  .hasStarted &&
                                                              !_ending,
                                                          level: level,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (!_hasStarted) ...[
                                    _ReadinessCard(
                                      readyFocus: _readyFocus,
                                      busy:
                                          _starting ||
                                          _checkingReadiness ||
                                          _countdown != null,
                                      starting: _starting,
                                      noiseChecking: _noiseChecking,
                                      noiseResult: _noiseResult,
                                      enforceDeviceReadiness:
                                          widget.enforceDeviceReadiness,
                                      cameraReady: _cameraReady,
                                      cameraStatus: _cameraStatus,
                                      onRetryCamera: () =>
                                          unawaited(_retryCamera()),
                                      onOpenSettings: () =>
                                          unawaited(openAppSettings()),
                                      onReady: _beginCountdown,
                                      onDeviceCheck: () async {
                                        final generation =
                                            ++_readinessGeneration;
                                        setState(
                                          () => _checkingReadiness = true,
                                        );
                                        await _stopAmbientNoise();
                                        if (!context.mounted ||
                                            _leaving ||
                                            generation !=
                                                _readinessGeneration) {
                                          return;
                                        }
                                        await Navigator.of(context).push(
                                          _practiceReadinessRoute(
                                            context,
                                            (_) => const DeviceCheckScreen(
                                              returnToPreview: true,
                                            ),
                                          ),
                                        );
                                        if (mounted && !_leaving) {
                                          setState(
                                            () => _checkingReadiness = false,
                                          );
                                          unawaited(_resumeAmbientNoise());
                                        }
                                      },
                                    ),
                                  ],
                                  if (_hasStarted) ...[
                                    const SizedBox(height: 14),
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'Monitoring',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      setup.enableLiveFeedback
                                          ? 'Live estimates · final results use the completed rehearsal'
                                          : 'Live alerts off · final monitoring follows your settings',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    ResponsiveCardGrid(
                                      spacing: 10,
                                      children: [
                                        _LiveMetric(
                                          key: const Key('live_pace_metric'),
                                          label: 'Speaking Pace',
                                          value: paceValue,
                                          icon: Icons.speed_rounded,
                                          good: paceIsGood,
                                          enabled:
                                              livePaceEnabled &&
                                              _livePaceLabel != null,
                                          description: paceDescription,
                                        ),
                                        ValueListenableBuilder<String>(
                                          valueListenable: _postureStatus,
                                          builder: (context, posture, child) =>
                                              _LiveMetric(
                                                label: 'Posture',
                                                value: setup.monitorBodyLanguage
                                                    ? posture
                                                    : 'Off',
                                                icon: Icons
                                                    .accessibility_new_rounded,
                                                good: posture == 'Good',
                                                enabled:
                                                    setup.monitorBodyLanguage,
                                                description: switch (posture) {
                                                  'Good' =>
                                                    'Upper body is steady',
                                                  'Adjust' =>
                                                    'Straighten your posture',
                                                  'Unavailable' =>
                                                    'Posture analysis is unavailable',
                                                  _ =>
                                                    'Keep shoulders and hips visible',
                                                },
                                              ),
                                        ),
                                        ValueListenableBuilder<
                                          CameraFramingState
                                        >(
                                          valueListenable: _cameraFramingStatus,
                                          builder: (context, framing, child) =>
                                              _LiveMetric(
                                                key: const Key(
                                                  'camera_position_metric',
                                                ),
                                                label: 'Camera Position',
                                                value: setup.monitorBodyLanguage
                                                    ? cameraFramingLabel(
                                                        framing,
                                                      )
                                                    : 'Off',
                                                icon: Icons.fit_screen_rounded,
                                                good:
                                                    framing ==
                                                    CameraFramingState.proper,
                                                enabled:
                                                    setup.monitorBodyLanguage,
                                                description: switch (framing) {
                                                  CameraFramingState.tooClose =>
                                                    'Move slightly farther away',
                                                  CameraFramingState.proper =>
                                                    'Upper body is framed well',
                                                  CameraFramingState.tooFar =>
                                                    'Move slightly closer',
                                                  CameraFramingState
                                                      .unavailable =>
                                                    'Keep shoulders and hips visible',
                                                },
                                              ),
                                        ),
                                        ValueListenableBuilder<
                                          FaceAttentionState
                                        >(
                                          valueListenable: _faceStatus,
                                          builder: (context, face, child) =>
                                              _LiveMetric(
                                                key: const Key(
                                                  'camera_attention_metric',
                                                ),
                                                label: 'Head Direction',
                                                value:
                                                    setup.monitorCameraAttention
                                                    ? faceAttentionLabel(face)
                                                    : 'Off',
                                                icon: Icons.center_focus_strong,
                                                good:
                                                    face ==
                                                    FaceAttentionState
                                                        .facingCamera,
                                                enabled:
                                                    setup
                                                        .monitorCameraAttention &&
                                                    face !=
                                                        FaceAttentionState
                                                            .unavailable,
                                                description:
                                                    'Estimated head orientation, not eye contact',
                                              ),
                                        ),
                                        _LiveMetric(
                                          key: const Key('filler_metric'),
                                          label: 'Fillers Detected',
                                          value: setup.monitorFillers
                                              ? 'After session'
                                              : 'Off',
                                          icon: Icons.chat_bubble_outline,
                                          good: false,
                                          enabled: setup.monitorFillers,
                                          description:
                                              'Final totals use your full transcript',
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_countdown != null)
              Positioned.fill(
                child: FocusScope(
                  child: ColoredBox(
                    color: const Color(0x99071526),
                    child: ScrollableCenter(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Get ready',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Semantics(
                            liveRegion: true,
                            child: SizedBox(
                              width: 156,
                              height: 156,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox.expand(
                                    child: CircularProgressIndicator(
                                      value: _countdown! / 3,
                                      strokeWidth: 7,
                                      backgroundColor: Colors.white24,
                                      color: cyanAccent,
                                    ),
                                  ),
                                  Text(
                                    '$_countdown',
                                    key: const Key('readiness_countdown'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 64,
                                      fontWeight: FontWeight.w900,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Recording begins after the countdown.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            key: const Key('cancel_countdown'),
                            focusNode: _cancelFocus,
                            onPressed: _cancelCountdown,
                            child: const Text(
                              'Cancel',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (processing)
              Positioned.fill(
                child: FocusScope(
                  autofocus: true,
                  child: ColoredBox(
                    color: const Color(0xD9071526),
                    child: ScrollableCenter(
                      child: Container(
                        key: const Key('transcribing_rehearsal'),
                        margin: const EdgeInsets.all(28),
                        constraints: const BoxConstraints(maxWidth: 360),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF102A43),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: const Color(0xFF2D5678)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (MediaQuery.disableAnimationsOf(context))
                              const Icon(
                                Icons.hourglass_top_rounded,
                                color: cyanAccent,
                                size: 36,
                              )
                            else
                              const CircularProgressIndicator(
                                color: cyanAccent,
                              ),
                            const SizedBox(height: 20),
                            Semantics(
                              container: true,
                              liveRegion: true,
                              child: Text(
                                _transcribing
                                    ? 'Transcribing rehearsal...'
                                    : 'Finishing recording...',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Keep this screen open while SpeakSync processes your audio.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFFB9C9D9),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CameraStage extends StatelessWidget {
  const _CameraStage({
    required this.controller,
    required this.cameraReady,
    required this.cameraEnabled,
    required this.cameraStatus,
    required this.recording,
    required this.showFramingGuide,
    required this.feedback,
  });

  final CameraController? controller;
  final bool cameraReady;
  final bool cameraEnabled;
  final String cameraStatus;
  final bool recording;
  final bool showFramingGuide;
  final Widget feedback;

  @override
  Widget build(BuildContext context) {
    final activeController = controller;
    if (cameraReady &&
        activeController != null &&
        activeController.value.isInitialized) {
      return ValueListenableBuilder<CameraValue>(
        valueListenable: activeController,
        builder: (context, value, child) {
          if (!cameraEnabled) {
            return _buildFrame(
              context: context,
              aspectRatio:
                  MediaQuery.orientationOf(context) == Orientation.landscape
                  ? 16 / 9
                  : 9 / 16,
              preview: const _CameraOffView(),
              showRecordingBadge: false,
            );
          }

          final previewAspectRatio = _previewAspectRatio(value);
          final cameraFeed = kIsWeb
              ? activeController.buildPreview()
              : CameraPreview(activeController);
          final portraitPreview = FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: previewAspectRatio * 1000,
              height: 1000,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  cameraFeed,
                  if (showFramingGuide)
                    const IgnorePointer(
                      child: CustomPaint(painter: _FramingGuidePainter()),
                    ),
                ],
              ),
            ),
          );
          return _buildFrame(
            context: context,
            aspectRatio:
                MediaQuery.orientationOf(context) == Orientation.landscape
                ? 16 / 9
                : 9 / 16,
            preview: portraitPreview,
            showRecordingBadge: recording,
          );
        },
      );
    }

    return _buildFrame(
      context: context,
      aspectRatio: MediaQuery.orientationOf(context) == Orientation.landscape
          ? 16 / 9
          : 9 / 16,
      showRecordingBadge: false,
      preview: ColoredBox(
        color: const Color(0xFF102A46),
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.videocam_outlined,
                    color: Color(0xFF9EB1C7),
                    size: 52,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Camera preview will appear here',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    cameraStatus,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF9EB1C7),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  double _previewAspectRatio(CameraValue value) {
    // Browser webcams already report the orientation in their raw aspect
    // ratio. Inverting that feed to match the narrow browser window crops it
    // heavily and looks like digital zoom.
    if (kIsWeb) {
      return value.aspectRatio.isFinite && value.aspectRatio > 0
          ? value.aspectRatio
          : 4 / 3;
    }

    final orientation = value.isRecordingVideo
        ? value.recordingOrientation ?? value.deviceOrientation
        : value.previewPauseOrientation ??
              value.lockedCaptureOrientation ??
              value.deviceOrientation;
    final isLandscape =
        orientation == DeviceOrientation.landscapeLeft ||
        orientation == DeviceOrientation.landscapeRight;
    final ratio = isLandscape ? value.aspectRatio : 1 / value.aspectRatio;
    return ratio.isFinite && ratio > 0 ? ratio : 3 / 4;
  }

  Widget _buildFrame({
    required BuildContext context,
    required double aspectRatio,
    required Widget preview,
    bool showRecordingBadge = true,
  }) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _cameraFrameWidth(context)),
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: Semantics(
            label: 'Live rehearsal camera. Keep your face and waist visible.',
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFF071526),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFF294966)),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: const Color(0xFF071526),
                    child: SizedBox.expand(child: preview),
                  ),
                  Positioned.fill(child: feedback),
                  if (showRecordingBadge)
                    Positioned(
                      right: 14,
                      bottom: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCCB42318),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, color: Colors.white, size: 9),
                            SizedBox(width: 6),
                            Text(
                              'Audio REC',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Static framing aid only; not a detection boundary or a pose estimate.
class _FramingGuidePainter extends CustomPainter {
  const _FramingGuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      size.width * .12,
      size.height * .14,
      size.width * .76,
      size.height * .72,
    );
    final length = size.shortestSide * .075;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .65)
      ..strokeWidth = size.shortestSide * .006
      ..strokeCap = StrokeCap.round;
    for (final (corner, dx, dy) in [
      (rect.topLeft, 1, 1),
      (rect.topRight, -1, 1),
      (rect.bottomLeft, 1, -1),
      (rect.bottomRight, -1, -1),
    ]) {
      canvas.drawLine(corner, corner + Offset(dx * length, 0), paint);
      canvas.drawLine(corner, corner + Offset(0, dy * length), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FramingGuidePainter oldDelegate) => false;
}

class _CameraOffView extends StatelessWidget {
  const _CameraOffView();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF071526),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              color: Color(0xFF9EB1C7),
              size: 48,
            ),
            SizedBox(height: 10),
            Text(
              'Camera off',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MicrophoneLevelIndicator extends StatelessWidget {
  const _MicrophoneLevelIndicator({required this.enabled, required this.level});

  final bool enabled;
  final double level;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? const Color(0xFF5FE3B3) : const Color(0xFFBAC8D7);
    return Semantics(
      label: enabled ? 'Microphone active' : 'Microphone inactive',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xD9142535),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: .55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              enabled ? Icons.mic_rounded : Icons.mic_off_rounded,
              color: color,
              size: 15,
            ),
            const SizedBox(width: 6),
            SizedBox(
              height: 16,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: List.generate(5, (index) {
                  // A volume meter: each bar has a higher input threshold.
                  final movement = enabled
                      ? (level * 5 - index).clamp(0.0, 1.0)
                      : 0.0;
                  return AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 80),
                    width: 2.5,
                    height: 4 + (movement * 12),
                    margin: const EdgeInsets.symmetric(horizontal: 1.2),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              enabled ? 'Mic active' : 'Mic off',
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaControls extends StatelessWidget {
  const _MediaControls({
    required this.microphoneFocus,
    required this.microphoneEnabled,
    required this.cameraEnabled,
    required this.onMicrophonePressed,
    required this.onCameraPressed,
  });

  final bool microphoneEnabled;
  final FocusNode microphoneFocus;
  final bool cameraEnabled;
  final VoidCallback? onMicrophonePressed;
  final VoidCallback? onCameraPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF102A46),
      elevation: 0,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: const Color(0xFF57718C)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MediaControlButton(
              key: const Key('toggle_microphone'),
              focusNode: microphoneFocus,
              enabled: microphoneEnabled,
              enabledIcon: Icons.mic_rounded,
              disabledIcon: Icons.mic_off_rounded,
              enabledLabel: 'Turn microphone off',
              disabledLabel: 'Turn microphone on',
              onPressed: onMicrophonePressed,
            ),
            const SizedBox(width: 6),
            _MediaControlButton(
              key: const Key('toggle_camera'),
              enabled: cameraEnabled,
              enabledIcon: Icons.videocam_rounded,
              disabledIcon: Icons.videocam_off_rounded,
              enabledLabel: 'Turn camera off',
              disabledLabel: 'Turn camera on',
              onPressed: onCameraPressed,
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaControlButton extends StatelessWidget {
  const _MediaControlButton({
    this.focusNode,
    super.key,
    required this.enabled,
    required this.enabledIcon,
    required this.disabledIcon,
    required this.enabledLabel,
    required this.disabledLabel,
    required this.onPressed,
  });

  final bool enabled;
  final IconData enabledIcon;
  final IconData disabledIcon;
  final String enabledLabel;
  final FocusNode? focusNode;
  final String disabledLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = enabled ? enabledLabel : disabledLabel;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: IconButton(
          focusNode: focusNode,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            backgroundColor: enabled ? const Color(0xFF245B86) : errorRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
          ),
          icon: Icon(enabled ? enabledIcon : disabledIcon),
        ),
      ),
    );
  }
}

class _LiveMetric extends StatelessWidget {
  const _LiveMetric({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.good,
    required this.enabled,
    required this.description,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool good;
  final bool enabled;
  final String description;

  @override
  Widget build(BuildContext context) {
    final hasLiveMeasurement =
        enabled &&
        !const [
          'Off',
          'After session',
          'Listening...',
          'Mic off',
          'Unavailable',
          'Position yourself',
        ].contains(value);
    final color = !hasLiveMeasurement
        ? const Color(0xFFBAC8D7)
        : good
        ? const Color(0xFF5FE3B3)
        : const Color(0xFFFFA24C);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFF102A46),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF294966)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFC3D0DE),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value == 'Off' ? 'Monitoring disabled' : description,
            style: const TextStyle(
              color: Color(0xFFBAC8D7),
              fontSize: 11,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

String transcriptionRecoveryMessage(TranscriptionException error) {
  // The provider also uses apiFailure for local upload limits and unsupported
  // formats. Waiting for connectivity won't fix these recording problems.
  final reason = error.message.toLowerCase();
  if (error.type == TranscriptionFailureType.apiFailure) {
    if (reason.contains('too large') || reason.contains('upload limit')) {
      return '${error.message} Choose a shorter target duration for a new rehearsal.';
    }
    if (reason.contains('format')) {
      return '${error.message} Ask your teacher to check the recording format before starting a new rehearsal.';
    }
    if (reason.contains('rejected access') || reason.contains('credits')) {
      return 'The transcription service could not authorize this request. Ask your teacher to check the account and access settings before starting a new rehearsal.';
    }
  }
  final guidance = switch (error.type) {
    TranscriptionFailureType.noInternet => 'Reconnect to the internet',
    TranscriptionFailureType.missingApiKey =>
      'Ask your teacher to check transcription setup',
    TranscriptionFailureType.emptyTranscript =>
      'Check your microphone and speak clearly in a quieter place',
    TranscriptionFailureType.missingAudio =>
      'Check the microphone and recording length',
    TranscriptionFailureType.timeout =>
      'Check your connection and wait a moment',
    TranscriptionFailureType.apiFailure ||
    TranscriptionFailureType.invalidResponse =>
      'Wait for the service to recover or ask your teacher for help',
  };
  return '${error.message} $guidance before starting a new rehearsal.';
}

class AnalyzingScreen extends StatefulWidget {
  const AnalyzingScreen({super.key, this.transcriptionErrorMessage});

  final String? transcriptionErrorMessage;

  @override
  State<AnalyzingScreen> createState() => _AnalyzingScreenState();
}

class _AnalyzingScreenState extends State<AnalyzingScreen> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer ??= Timer(AppTimingScope.of(context).analysisDuration, () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        _practiceReadinessRoute(
          context,
          (_) => ReportScreen(
            transcriptionErrorMessage: widget.transcriptionErrorMessage,
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: ScrollableCenter(
            child: PageFrame(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 118,
                    height: 118,
                    decoration: BoxDecoration(
                      color: primaryBlue.withValues(alpha: .08),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(30),
                    child: const Icon(
                      Icons.summarize_outlined,
                      size: 48,
                      color: primaryBlue,
                    ),
                  ),
                  const SizedBox(height: 34),
                  const Text(
                    'Preparing your performance report...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: navy,
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Rehearsal complete. Opening your report with the available measurements.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF617085),
                      fontSize: 15,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (widget.transcriptionErrorMessage != null) ...[
                    InfoBanner(
                      icon: Icons.warning_amber_rounded,
                      title: 'Transcript unavailable',
                      message: widget.transcriptionErrorMessage!,
                      color: warningOrange,
                    ),
                    const SizedBox(height: 20),
                  ],
                  const Text(
                    'PREPARING RESULTS',
                    style: TextStyle(
                      color: accentTeal,
                      fontSize: 11,
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, this.transcriptionErrorMessage});
  final String? transcriptionErrorMessage;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  bool _saved = false;
  bool _saving = false;
  bool _leaveDialogOpen = false;

  Future<void> _returnHome() async {
    if (_saving || _leaveDialogOpen) return;
    if (!_saved &&
        AppStateScope.of(context, listen: false).currentReport != null) {
      _leaveDialogOpen = true;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Leave without saving?'),
          content: const Text(
            'This attempt will not appear in Rehearsals or Progress unless you save it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep report'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Leave report'),
            ),
          ],
        ),
      );
      _leaveDialogOpen = false;
      if (!mounted || confirmed != true) return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      _practiceReadinessRoute(context, (_) => const MainShell()),
      (route) => false,
    );
  }

  Future<void> _saveOrView() async {
    if (_saved) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) =>
              const MainShell(initialIndex: MainShell.progressIndex),
        ),
        (route) => false,
      );
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final state = AppStateScope.of(context, listen: false);
      final saved = await state.saveCurrentReport();
      if (!mounted) return;
      setState(() {
        _saved = true;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !state.hasPersistentStorage
                ? 'Session is temporary and will not persist after the app closes.'
                : saved
                ? 'Session saved to Progress.'
                : 'This session is already in Progress.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to save this session: $error')),
      );
    }
  }

  Future<void> _practiceTopicAgain(PracticeSession report) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (!_saved) {
        final state = AppStateScope.of(context, listen: false);
        await state.saveCurrentReport();
        if (mounted && !state.hasPersistentStorage) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Previous attempt is temporary and will not persist after the app closes.',
              ),
            ),
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _saved = true;
        _saving = false;
      });
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PracticeSetupScreen(initialSession: report),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Save this attempt before practicing the topic again: $error',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = AppStateScope.of(context).currentReport;
    if (report == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Performance Report')),
        body: Center(
          child: FilledButton(
            onPressed: () => Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute<void>(builder: (_) => const MainShell()),
              (route) => false,
            ),
            child: const Text('Return Home'),
          ),
        ),
      );
    }
    final fillerAnalysis = report.fillerAnalysis;
    final fillers = fillerAnalysis.counts.entries
        .where((entry) => report.monitorFillers && entry.value > 0)
        .toList();
    return PopScope(
      canPop: _saved && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_returnHome());
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Performance Report'),
          automaticallyImplyLeading: false,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            child: PageFrame(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RehearsalReportSummary(session: report),
                  if (widget.transcriptionErrorMessage != null &&
                      (report.textTranscript?.trim().isEmpty ?? true)) ...[
                    UiStyle.headingGap,
                    InfoBanner(
                      key: const Key('report_transcription_error'),
                      icon: Icons.warning_amber_rounded,
                      title: 'Transcript unavailable',
                      message: widget.transcriptionErrorMessage!,
                      color: warningOrange,
                    ),
                  ],
                  UiStyle.sectionGap,
                  const SectionHeader('Delivery breakdown'),
                  UiStyle.headingGap,
                  SpeakingPaceCard(
                    pace: report.speakingPace,
                    enabled: report.monitorPace,
                    audioIncomplete: report.speechAudioIncomplete == true,
                  ),
                  const SizedBox(height: 10),
                  FillerFrequencyCard(
                    analysis: fillerAnalysis,
                    enabled: report.monitorFillers,
                    audioIncomplete: report.speechAudioIncomplete == true,
                  ),
                  if (report.speechAudioIncomplete == true) ...[
                    const SizedBox(height: 10),
                    const InfoBanner(
                      icon: Icons.mic_off_outlined,
                      title: 'Incomplete speech recording',
                      message:
                          'The microphone was muted or the app was backgrounded. The transcript may omit speech; pace, filler, and overall scores are unavailable.',
                    ),
                  ],
                  if (report.speechAudioIncomplete == null &&
                      report.provisionalOverallScore != null) ...[
                    const SizedBox(height: 10),
                    const InfoBanner(
                      icon: Icons.info_outline_rounded,
                      title: 'Recording completeness unknown',
                      message:
                          'This older report did not record whether speech capture was interrupted. Its existing score is not eligible for ranking.',
                    ),
                  ],
                  const SizedBox(height: 10),
                  VisualCoverageBanner(session: report),
                  const SizedBox(height: 10),
                  const SizedBox(height: 10),
                  VisualMeasurementCards(session: report),
                  UiStyle.sectionGap,
                  const SectionHeader('Performance Scores'),
                  UiStyle.headingGap,
                  ProvisionalScoringPanel(summary: report.performanceScoring),
                  UiStyle.sectionGap,
                  SectionHeader(
                    report.speechAudioIncomplete == true
                        ? 'Observed fillers in partial transcript'
                        : 'Filler frequencies',
                  ),
                  UiStyle.headingGap,
                  Card(
                    child: Padding(
                      padding: UiStyle.cardPadding,
                      child: fillers.isEmpty
                          ? Text(
                              !report.monitorFillers
                                  ? 'Filler monitoring was off for this rehearsal.'
                                  : fillerAnalysis.hasTranscript
                                  ? 'No listed filler words were found in the transcript.'
                                  : 'Filler detection requires a transcript.',
                              style: const TextStyle(
                                color: Color(0xFF617085),
                                height: 1.45,
                              ),
                            )
                          : Column(
                              children: fillers
                                  .map(
                                    (entry) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 7,
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 17,
                                            backgroundColor: warningOrange
                                                .withValues(alpha: .1),
                                            foregroundColor: statusTextColor(
                                              warningOrange,
                                            ),
                                            child: Text(
                                              '${entry.value}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              entry.key,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            entry.value == 1
                                                ? '1 time'
                                                : '${entry.value} times',
                                            style: const TextStyle(
                                              color: Color(0xFF617085),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                    ),
                  ),
                  if (report.textTranscript != null) ...[
                    UiStyle.sectionGap,
                    const SectionHeader('Text transcript'),
                    UiStyle.headingGap,
                    RehearsalTranscriptCard(transcript: report.textTranscript!),
                  ],
                  if (report.hasScriptComparison) ...[
                    UiStyle.sectionGap,
                    ScriptComparisonSummary(
                      documentName: report.referenceDocumentName,
                      result: report.scriptComparison!,
                    ),
                  ],
                  UiStyle.sectionGap,
                  const SectionHeader('Upper-body feedback'),
                  UiStyle.headingGap,
                  Card(
                    child: Padding(
                      padding: UiStyle.cardPadding,
                      child: Text(
                        report.postureCoachingRecommendation,
                        style: const TextStyle(
                          color: Color(0xFF334155),
                          height: 1.5,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  UiStyle.sectionGap,
                  const SectionHeader('Coaching tips'),
                  UiStyle.headingGap,
                  CoachingTipsPanel(session: report),
                  UiStyle.sectionGap,
                  const SectionHeader('Next steps'),
                  UiStyle.headingGap,
                  FilledButton.icon(
                    key: const Key('save_progress'),
                    onPressed: _saving ? null : _saveOrView,
                    icon: Icon(
                      _saving
                          ? Icons.hourglass_top_rounded
                          : _saved
                          ? Icons.insights_rounded
                          : Icons.bookmark_add_outlined,
                    ),
                    label: Text(
                      _saving
                          ? 'Saving...'
                          : _saved
                          ? 'View Progress'
                          : 'Save to Progress',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 54),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('practice_topic_again_report'),
                    onPressed: _saving
                        ? null
                        : () => _practiceTopicAgain(report),
                    icon: const Icon(Icons.replay_rounded),
                    label: const Text('Practice This Topic Again'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 52),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _saving ? null : _returnHome,
                    child: const SizedBox(
                      width: double.infinity,
                      child: Text('Return Home', textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
