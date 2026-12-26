import 'package:hive_flutter/hive_flutter.dart';

import '../models/app_preferences.dart';
import '../models/filler_word_log.dart';
import '../models/performance_report.dart';
import '../models/practice_session.dart';
import '../models/practice_settings.dart';
import '../models/rehearsal_session.dart';
import '../models/speech_profile.dart';
import '../models/user_model.dart';
import '../services/performance_scoring.dart';
import '../services/filler_analysis.dart';
import '../services/speaking_pace.dart';
import 'hive_box_names.dart';

class StorageException implements Exception {
  const StorageException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => cause == null ? message : '$message: $cause';
}

class HiveRepository {
  static const supportedSpeechTypes = <String>{
    'Prepared',
    'Persuasive',
    'Impromptu',
  };

  late final Box<User> _users;
  late final Box<AppPreferences> _preferences;
  late final Box<SpeechProfile> _speechProfiles;
  late final Box<RehearsalSession> _sessions;
  late final Box<FillerWordLog> _fillerLogs;
  late final Box<PerformanceReport> _reports;
  late final Box<dynamic> _metadata;

  Future<void> initializeStorage({String? storagePath}) async {
    try {
      if (storagePath == null) {
        await Hive.initFlutter();
      } else {
        Hive.init(storagePath);
      }
      _registerAdapters();
      _users = await Hive.openBox<User>(HiveBoxNames.users);
      _preferences = await Hive.openBox<AppPreferences>(
        HiveBoxNames.appPreferences,
      );
      _speechProfiles = await Hive.openBox<SpeechProfile>(
        HiveBoxNames.speechProfiles,
      );
      _sessions = await Hive.openBox<RehearsalSession>(
        HiveBoxNames.rehearsalSessions,
      );
      _fillerLogs = await Hive.openBox<FillerWordLog>(
        HiveBoxNames.fillerWordLogs,
      );
      _reports = await Hive.openBox<PerformanceReport>(
        HiveBoxNames.performanceReports,
      );
      _metadata = await Hive.openBox<dynamic>(HiveBoxNames.applicationMetadata);
      await _migrateLegacyUsers();
    } catch (error) {
      throw StorageException('Unable to initialize local storage', error);
    }
  }

  void _registerAdapters() {
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(UserAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(AppPreferencesAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(SpeechProfileAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(RehearsalSessionAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(FillerWordLogAdapter());
    }
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(PerformanceReportAdapter());
    }
  }

  Future<void> _migrateLegacyUsers() async {
    if (_metadata.get(
          StorageMetadataKeys.legacyUsersMigrated,
          defaultValue: false,
        ) ==
        true) {
      return;
    }

    try {
      if (await Hive.boxExists(HiveBoxNames.legacyUsers)) {
        final legacyBox = await Hive.openBox<User>(HiveBoxNames.legacyUsers);
        for (final user in legacyBox.values) {
          await saveUserProfile(user);
        }
        await legacyBox.close();
        await Hive.deleteBoxFromDisk(HiveBoxNames.legacyUsers);
      }
      await _metadata.put(StorageMetadataKeys.legacyUsersMigrated, true);
    } catch (error) {
      throw StorageException('Unable to migrate legacy user profiles', error);
    }
  }

  bool get keepSignedIn =>
      _metadata.get(StorageMetadataKeys.keepSignedIn, defaultValue: true) ==
      true;

  Future<void> setKeepSignedIn(bool value) =>
      _metadata.put(StorageMetadataKeys.keepSignedIn, value);

  Future<void> recordPrivacyAcceptance(String userId, String version) async {
    _requireId(userId, 'userId');
    _requireUser(userId);
    await _metadata.put(StorageMetadataKeys.privacyAcceptance(userId), {
      'version': version,
      'acceptedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> saveUserProfile(User user) async {
    _requireId(user.userId, 'userId');
    final normalizedEmail = user.email.trim().toLowerCase();
    if (user.firstName.trim().isEmpty ||
        user.lastName.trim().isEmpty ||
        normalizedEmail.isEmpty) {
      throw const StorageException(
        'A user profile requires a first name, last name, and email',
      );
    }
    final emailIsUsed = _users.values.any(
      (existing) =>
          existing.userId != user.userId &&
          existing.email.trim().toLowerCase() == normalizedEmail,
    );
    if (emailIsUsed) {
      throw StorageException(
        'A user profile already uses the email $normalizedEmail',
      );
    }
    user.email = normalizedEmail;
    try {
      await _users.put(user.userId, user);
    } catch (error) {
      throw StorageException('Unable to save the user profile', error);
    }
  }

  User? getUserProfile([String userId = AppUserIds.demo]) => _users.get(userId);

  Future<void> savePreferences(AppPreferences preferences) async {
    _requireId(preferences.userId, 'userId');
    _requireUser(preferences.userId);
    try {
      await _preferences.put(preferences.userId, preferences);
    } catch (error) {
      throw StorageException('Unable to save application preferences', error);
    }
  }

  AppPreferences? getPreferences([String userId = AppUserIds.demo]) =>
      _preferences.get(userId);

  // Only newly created local profiles opt in. An absent flag on a pre-update
  // profile must not send a returning student back through onboarding.
  Future<void> beginWelcome(String userId) async {
    _requireId(userId, 'userId');
    final key = StorageMetadataKeys.welcomePending(userId);
    if (!_metadata.containsKey(key) && !hasCompletedTutorial(userId)) {
      await _metadata.put(key, true);
    }
  }

  bool welcomePending(String userId) =>
      _metadata.get(StorageMetadataKeys.welcomePending(userId)) == true;

  String? preferredName(String userId) =>
      _metadata.get(StorageMetadataKeys.preferredName(userId)) as String?;

  Future<void> savePreferredName(String userId, String? name) async {
    _requireUser(userId);
    await _metadata.putAll({
      StorageMetadataKeys.welcomePending(userId): false,
      StorageMetadataKeys.preferredName(userId): name,
    });
  }

  bool hasCompletedTutorial(String userId) {
    _requireId(userId, 'userId');
    return _metadata.get(
          StorageMetadataKeys.tutorialCompleted(userId),
          defaultValue: false,
        ) ==
        true;
  }

  Future<void> markTutorialCompleted(String userId) async {
    _requireId(userId, 'userId');
    try {
      await _metadata.put(StorageMetadataKeys.tutorialCompleted(userId), true);
    } catch (error) {
      throw StorageException('Unable to save tutorial progress', error);
    }
  }

  Future<void> saveSpeechProfile(SpeechProfile profile) async {
    _requireId(profile.speechProfileId, 'speechProfileId');
    _requireId(profile.userId, 'userId');
    _requireUser(profile.userId);
    _requireNonNegative(profile.targetDurationSeconds, 'target duration');
    _requireSupportedSpeechType(profile.speechType);
    if (profile.speechType == 'Impromptu') {
      throw const StorageException(
        'Impromptu rehearsals must not have a prepared speech profile',
      );
    }
    if (profile.speechContent?.trim().isEmpty ?? true) {
      throw const StorageException(
        'Prepared and persuasive speeches require a reference script',
      );
    }
    try {
      await _speechProfiles.put(profile.speechProfileId, profile);
    } catch (error) {
      throw StorageException('Unable to save the speech profile', error);
    }
  }

  List<SpeechProfile> getSpeechProfiles([String userId = AppUserIds.demo]) {
    final profiles = _speechProfiles.values
        .where((profile) => profile.userId == userId)
        .toList();
    profiles.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return profiles;
  }

  Future<void> saveRehearsalSession(RehearsalSession session) async {
    _validateSession(session);
    try {
      await _sessions.put(session.sessionId, session);
    } catch (error) {
      throw StorageException('Unable to save the rehearsal session', error);
    }
  }

  List<RehearsalSession> getAllRehearsalSessions([
    String userId = AppUserIds.demo,
  ]) {
    final sessions = _sessions.values
        .where((session) => session.userId == userId)
        .toList();
    sessions.sort((a, b) => b.sessionDate.compareTo(a.sessionDate));
    return sessions;
  }

  Future<void> saveFillerWordLogs(
    String sessionId,
    List<FillerWordLog> logs,
  ) async {
    _requireSession(sessionId);
    final logIds = <String>{};
    for (final log in logs) {
      _validateFillerLog(log, sessionId);
      if (!logIds.add(log.logId)) {
        throw StorageException('Duplicate filler log ID: ${log.logId}');
      }
    }

    final existingKeys = _fillerLogs.keys
        .where((key) => _fillerLogs.get(key)?.sessionId == sessionId)
        .toList();
    try {
      await _fillerLogs.deleteAll(existingKeys);
      await _fillerLogs.putAll({for (final log in logs) log.logId: log});
    } catch (error) {
      throw StorageException('Unable to save filler-word logs', error);
    }
  }

  List<FillerWordLog> getFillerLogsBySessionId(String sessionId) {
    final logs = _fillerLogs.values
        .where((log) => log.sessionId == sessionId)
        .toList();
    logs.sort((a, b) => a.fillerWord.compareTo(b.fillerWord));
    return logs;
  }

  Future<void> savePerformanceReport(PerformanceReport report) async {
    _validateReport(report);
    final existing = getPerformanceReportBySessionId(report.sessionId);
    if (existing != null && existing.reportId != report.reportId) {
      throw StorageException(
        'Session ${report.sessionId} already has a performance report',
      );
    }
    try {
      await _reports.put(report.reportId, report);
    } catch (error) {
      throw StorageException('Unable to save the performance report', error);
    }
  }

  PerformanceReport? getPerformanceReportBySessionId(String sessionId) {
    for (final report in _reports.values) {
      if (report.sessionId == sessionId) return report;
    }
    return null;
  }

  Future<bool> saveCompletedRehearsal({
    required PracticeSession practiceSession,
    PracticeSettings? settings,
    String userId = AppUserIds.demo,
  }) async {
    if (practiceSession.ownerUserId != null &&
        practiceSession.ownerUserId != userId) {
      throw const StorageException(
        'A rehearsal cannot be saved for another user',
      );
    }
    final existingSession = _sessions.get(practiceSession.id);
    if (existingSession != null && existingSession.userId != userId) {
      throw const StorageException('A session ID belongs to another user');
    }
    if (getPerformanceReportBySessionId(practiceSession.id) != null) {
      return false;
    }

    final records = _recordsFromPracticeSession(
      practiceSession,
      settings: settings,
      userId: userId,
    );
    _validateSession(records.session, requireRelationships: false);
    for (final log in records.logs) {
      _validateFillerLog(
        log,
        records.session.sessionId,
        requireExistingSession: false,
      );
    }

    final profile = records.profile;
    final previousProfile = profile == null
        ? null
        : _speechProfiles.get(profile.speechProfileId);
    final previousSession = _sessions.get(records.session.sessionId);
    final previousLogs = getFillerLogsBySessionId(records.session.sessionId);
    final previousReport = getPerformanceReportBySessionId(
      records.session.sessionId,
    );

    try {
      if (profile != null) await saveSpeechProfile(profile);
      await saveRehearsalSession(records.session);
      await saveFillerWordLogs(records.session.sessionId, records.logs);
      await savePerformanceReport(records.report);
      return true;
    } catch (error) {
      await _restoreAfterFailedSave(
        records,
        previousProfile: previousProfile,
        previousSession: previousSession,
        previousLogs: previousLogs,
        previousReport: previousReport,
      );
      if (error is StorageException) rethrow;
      throw StorageException('Unable to save the completed rehearsal', error);
    }
  }

  List<PracticeSession> getPracticeSessions([String userId = AppUserIds.demo]) {
    final result = <PracticeSession>[];
    for (final session in getAllRehearsalSessions(userId)) {
      final report = getPerformanceReportBySessionId(session.sessionId);
      if (report == null) continue;
      result.add(_toPracticeSession(session, report));
    }
    return result;
  }

  /// Topic history also includes session records that have no saved report.
  /// They are never marked as completed or given synthesized measurements.
  List<PracticeSession> getTopicHistory(String userId) {
    return getAllRehearsalSessions(userId).map((session) {
      final report = getPerformanceReportBySessionId(session.sessionId);
      if (report != null) return _toPracticeSession(session, report);
      final profile = session.speechProfileId == null
          ? null
          : _speechProfiles.get(session.speechProfileId);
      final ownedProfile = profile?.userId == userId ? profile : null;
      return PracticeSession(
        id: session.sessionId,
        ownerUserId: session.userId,
        isIncompleteRehearsal: true,
        title: session.speechTitle,
        speechType: session.speechType,
        languageMode: session.languageMode,
        dateTime: session.sessionDate,
        duration: Duration(seconds: session.durationSeconds),
        overallScore: null,
        paceScore: null,
        fillerScore: null,
        postureScore: null,
        attentionScore: null,
        fillerCounts: const {},
        coachingTips: const [],
        isPrototypeData: false,
        monitorPace: session.speakingPaceEnabled,
        monitorFillers: session.fillerWordEnabled,
        monitorBodyLanguage: session.bodyLanguageEnabled,
        monitorCameraAttention: session.cameraAttentionEnabled,
        referenceScript: ownedProfile?.speechContent,
        referenceDocumentName: ownedProfile?.sourceDocumentName,
      );
    }).toList();
  }

  Future<void> seedDemoDataOnce({
    required List<PracticeSession> sessions,
    required AppPreferences preferences,
  }) async {
    if (_metadata.get(
          StorageMetadataKeys.demoDataSeeded,
          defaultValue: false,
        ) ==
        true) {
      return;
    }

    if (_users.get(AppUserIds.demo) == null) {
      await saveUserProfile(
        User(
          userId: AppUserIds.demo,
          firstName: 'Demo',
          lastName: 'Speaker',
          email: 'student@speaksync.local',
          createdAt: DateTime.now(),
        ),
      );
    }
    if (_preferences.get(AppUserIds.demo) == null) {
      await savePreferences(preferences);
    }

    if (_sessions.isEmpty && _reports.isEmpty) {
      for (final session in sessions) {
        await saveCompletedRehearsal(practiceSession: session);
      }
    }
    await _metadata.put(StorageMetadataKeys.demoDataSeeded, true);
  }

  Future<int> restoreDemoData({
    required List<PracticeSession> sessions,
    required AppPreferences preferences,
  }) async {
    if (_users.get(AppUserIds.demo) == null) {
      await saveUserProfile(
        User(
          userId: AppUserIds.demo,
          firstName: 'Demo',
          lastName: 'Speaker',
          email: 'student@speaksync.local',
          createdAt: DateTime.now(),
        ),
      );
    }
    if (_preferences.get(AppUserIds.demo) == null) {
      await savePreferences(preferences);
    }

    var restored = 0;
    for (final session in sessions) {
      final saved = await saveCompletedRehearsal(practiceSession: session);
      if (saved) restored++;
    }
    await _metadata.put(StorageMetadataKeys.demoDataSeeded, true);
    return restored;
  }

  Future<void> deleteSessionWithRelatedData(String sessionId) async {
    _requireId(sessionId, 'sessionId');
    final session = _sessions.get(sessionId);
    if (session == null) return;
    final reportKeys = _reports.keys
        .where((key) => _reports.get(key)?.sessionId == sessionId)
        .toList();
    final logKeys = _fillerLogs.keys
        .where((key) => _fillerLogs.get(key)?.sessionId == sessionId)
        .toList();

    try {
      await _reports.deleteAll(reportKeys);
      await _fillerLogs.deleteAll(logKeys);
      await _sessions.delete(sessionId);
      final speechProfileId = session.speechProfileId;
      if (speechProfileId != null) {
        final profileStillUsed = _sessions.values.any(
          (item) => item.speechProfileId == speechProfileId,
        );
        if (!profileStillUsed) {
          await _speechProfiles.delete(speechProfileId);
        }
      }
    } catch (error) {
      throw StorageException('Unable to delete the rehearsal session', error);
    }
  }

  Future<void> clearPrototypeData() async {
    final sessionIds = _reports.values
        .where((report) => report.isPrototypeData)
        .map((report) => report.sessionId)
        .toSet();
    try {
      for (final sessionId in sessionIds) {
        await deleteSessionWithRelatedData(sessionId);
      }
    } catch (error) {
      if (error is StorageException) rethrow;
      throw StorageException('Unable to clear prototype data', error);
    }
  }

  Future<void> _restoreAfterFailedSave(
    _PracticeRecords records, {
    required SpeechProfile? previousProfile,
    required RehearsalSession? previousSession,
    required List<FillerWordLog> previousLogs,
    required PerformanceReport? previousReport,
  }) async {
    final profile = records.profile;
    if (profile != null && previousProfile == null) {
      await _speechProfiles.delete(profile.speechProfileId);
    } else if (previousProfile != null) {
      await _speechProfiles.put(
        previousProfile.speechProfileId,
        previousProfile,
      );
    }
    if (previousSession == null) {
      await _sessions.delete(records.session.sessionId);
    } else {
      await _sessions.put(previousSession.sessionId, previousSession);
    }
    final currentLogKeys = _fillerLogs.keys
        .where(
          (key) => _fillerLogs.get(key)?.sessionId == records.session.sessionId,
        )
        .toList();
    await _fillerLogs.deleteAll(currentLogKeys);
    await _fillerLogs.putAll({for (final log in previousLogs) log.logId: log});
    if (previousReport == null) {
      await _reports.delete(records.report.reportId);
    } else {
      await _reports.put(previousReport.reportId, previousReport);
    }
  }

  _PracticeRecords _recordsFromPracticeSession(
    PracticeSession practiceSession, {
    required PracticeSettings? settings,
    required String userId,
  }) {
    _requireId(practiceSession.id, 'sessionId');
    if (practiceSession.ownerUserId != null &&
        practiceSession.ownerUserId != userId) {
      throw const StorageException(
        'A rehearsal cannot be saved for another user',
      );
    }
    _requireNonNegative(practiceSession.duration.inSeconds, 'duration');
    final now = DateTime.now();
    final referenceScript = practiceSession.speechType == 'Impromptu'
        ? null
        : practiceSession.referenceScript ?? settings?.speechContent;
    final hasReferenceScript = referenceScript?.trim().isNotEmpty == true;
    final profileId = hasReferenceScript
        ? 'speech-${practiceSession.id}'
        : null;
    final targetSeconds = settings == null
        ? practiceSession.duration.inSeconds
        : _targetDurationSeconds(settings.selectedDuration);
    final transcript = practiceSession.textTranscript;
    final pace = practiceSession.speakingPace;
    final fillers = practiceSession.fillerAnalysis;
    final durationSeconds = practiceSession.duration.inSeconds;
    final expectedPaceScore =
        practiceSession.monitorPace && !practiceSession.isDemoSession
        ? PerformanceScoring.proportionalPaceScore(pace.wordsPerMinute)
        : null;
    final suppliedPaceScore = practiceSession.proportionalPaceScore;
    final suppliedOverallScore = practiceSession.numericalOverallScore;
    if (suppliedOverallScore != null &&
        (practiceSession.isPrototypeData ||
            practiceSession.overallScoringPolicyId !=
                PerformanceScoringPolicy.overallId ||
            practiceSession.performanceScoring.overall.score == null)) {
      throw const StorageException(
        'Overall score requires four consistent, policy-compatible components and precise visual evidence',
      );
    }
    final suppliedFillerScore = practiceSession.numericalFillerScore;
    if (practiceSession.speechAudioIncomplete == true &&
        (suppliedPaceScore != null ||
            suppliedFillerScore != null ||
            suppliedOverallScore != null)) {
      throw const StorageException(
        'Interrupted speech capture cannot produce speech or overall scores',
      );
    }
    if (suppliedFillerScore != null) {
      final expected = PerformanceScoring.finalFillerScore(
        fillers,
        practiceSession.duration,
        enabled:
            practiceSession.monitorFillers &&
            !practiceSession.isDemoSession &&
            !practiceSession.isPrototypeData,
      );
      if (practiceSession.fillerScoringPolicyId !=
              PerformanceScoringPolicy.fillerId ||
          expected == null ||
          !suppliedFillerScore.isFinite ||
          (suppliedFillerScore - expected).abs() > 1e-9 ||
          !PerformanceScoring.fillerCountsMatch(
            fillers.counts,
            practiceSession.fillerCounts,
          )) {
        throw const StorageException(
          'Numerical filler score requires consistent final transcript measurements and current policy',
        );
      }
    }
    if (suppliedPaceScore != null &&
        practiceSession.paceScoringPolicyId !=
            PerformanceScoringPolicy.currentId) {
      throw const StorageException(
        'A new P1 score requires the current pace policy identifier',
      );
    }
    if (suppliedPaceScore != null &&
        (expectedPaceScore == null ||
            (suppliedPaceScore - expectedPaceScore).abs() > 1e-9)) {
      throw const StorageException(
        'Proportional pace score does not match the final transcript WPM',
      );
    }

    final profile = profileId == null
        ? null
        : SpeechProfile(
            speechProfileId: profileId,
            userId: userId,
            speechTitle: practiceSession.title,
            speechType: practiceSession.speechType,
            languageMode: practiceSession.languageMode,
            targetDurationSeconds: targetSeconds,
            speechContent: referenceScript,
            sourceDocumentName:
                practiceSession.referenceDocumentName ??
                settings?.referenceDocumentName,
            createdAt: practiceSession.dateTime,
            updatedAt: now,
          );
    final session = RehearsalSession(
      sessionId: practiceSession.id,
      userId: userId,
      speechProfileId: profileId,
      speechTitle: practiceSession.title,
      speechType: practiceSession.speechType,
      languageMode: practiceSession.languageMode,
      targetDurationSeconds: targetSeconds,
      durationSeconds: durationSeconds,
      sessionDate: practiceSession.dateTime,
      liveAlertsEnabled: settings?.enableLiveFeedback ?? true,
      bodyLanguageEnabled:
          settings?.monitorBodyLanguage ?? practiceSession.monitorBodyLanguage,
      fillerWordEnabled:
          settings?.monitorFillers ?? practiceSession.monitorFillers,
      speakingPaceEnabled: settings?.monitorPace ?? practiceSession.monitorPace,
      cameraAttentionEnabled:
          settings?.monitorCameraAttention ??
          practiceSession.monitorCameraAttention,
    );
    final logs = fillers.offsets.entries
        .map(
          (entry) => FillerWordLog(
            logId: 'log-${practiceSession.id}-${_safeIdPart(entry.key)}',
            sessionId: practiceSession.id,
            fillerWord: entry.key,
            occurrenceCount: entry.value.length,
            detectedTimes: const [],
            transcriptOffsets: entry.value,
          ),
        )
        .toList();
    final report = PerformanceReport(
      reportId: 'report-${practiceSession.id}',
      sessionId: practiceSession.id,
      totalWords: pace.totalWords,
      wordsPerMinute: practiceSession.speechAudioIncomplete == true
          ? null
          : pace.wordsPerMinute,
      // Numeric legacy inputs are not evidence of a validated scoring policy.
      paceScore: null,
      proportionalPaceScore:
          session.speakingPaceEnabled && !practiceSession.isDemoSession
          ? suppliedPaceScore
          : null,
      paceScoringPolicyId:
          session.speakingPaceEnabled &&
              !practiceSession.isDemoSession &&
              suppliedPaceScore != null
          ? practiceSession.paceScoringPolicyId
          : null,
      fillerScore: null,
      numericalFillerScore:
          session.fillerWordEnabled &&
              !practiceSession.isDemoSession &&
              !practiceSession.isPrototypeData
          ? suppliedFillerScore
          : null,
      fillerScoringPolicyId:
          session.fillerWordEnabled &&
              !practiceSession.isDemoSession &&
              !practiceSession.isPrototypeData &&
              suppliedFillerScore != null
          ? practiceSession.fillerScoringPolicyId
          : null,
      goodPostureSeconds:
          !session.bodyLanguageEnabled ||
              practiceSession.postureAnalysisUnavailable
          ? null
          : practiceSession.goodPostureSeconds,
      postureScore: session.bodyLanguageEnabled
          ? practiceSession.measuredPosturePercentage
          : null,
      validPostureSeconds: session.bodyLanguageEnabled
          ? practiceSession.validPostureSeconds
          : null,
      cameraFramingMilliseconds: session.bodyLanguageEnabled
          ? practiceSession.cameraFramingMilliseconds
          : null,
      cameraFacingSeconds:
          session.cameraAttentionEnabled &&
              practiceSession.measuredAttentionPercentage != null
          ? practiceSession.cameraFacingSeconds
          : null,
      cameraScore: session.cameraAttentionEnabled
          ? practiceSession.measuredAttentionPercentage
          : null,
      validFaceAnalysisMilliseconds: session.cameraAttentionEnabled
          ? practiceSession.validFaceAnalysisMilliseconds
          : null,
      overallScore: null,
      speechAudioIncomplete: practiceSession.speechAudioIncomplete,
      numericalOverallScore: suppliedOverallScore,
      overallScoringPolicyId: suppliedOverallScore == null
          ? null
          : practiceSession.overallScoringPolicyId,
      postureAcceptableMicroseconds: session.bodyLanguageEnabled
          ? practiceSession.postureAcceptableMicroseconds
          : null,
      postureValidMicroseconds: session.bodyLanguageEnabled
          ? practiceSession.postureValidMicroseconds
          : null,
      cameraFacingMicroseconds: session.cameraAttentionEnabled
          ? practiceSession.cameraFacingMicroseconds
          : null,
      cameraValidMicroseconds: session.cameraAttentionEnabled
          ? practiceSession.cameraValidMicroseconds
          : null,
      coachingTips: List<String>.from(
        practiceSession.measuredCoachingTipsFor(
          includePace: session.speakingPaceEnabled,
          includeFillers: session.fillerWordEnabled,
          includePosture: session.bodyLanguageEnabled,
          includeCameraFacing: session.cameraAttentionEnabled,
        ),
      ),
      textTranscript: transcript,
      createdAt: now,
      fillerCounts: fillers.counts,
      recommendedPosture: session.bodyLanguageEnabled
          ? practiceSession.postureCoachingRecommendation
          : 'Upper-body monitoring was off for this rehearsal.',
      isPrototypeData: practiceSession.isPrototypeData,
      referenceScript: hasReferenceScript ? referenceScript : null,
      referenceDocumentName:
          practiceSession.referenceDocumentName ??
          settings?.referenceDocumentName,
      omittedScriptPortions: List<String>.from(
        practiceSession.omittedScriptPortions,
      ),
      addedTranscriptPortions: List<String>.from(
        practiceSession.addedTranscriptPortions,
      ),
      differentlyDeliveredPortions: List<String>.from(
        practiceSession.differentlyDeliveredPortions,
      ),
      totalScriptWords: practiceSession.totalScriptWords,
      matchedScriptWords: practiceSession.matchedScriptWords,
      scriptComparisonStatus: practiceSession.scriptComparisonStatus,
    );
    return _PracticeRecords(
      profile: profile,
      session: session,
      logs: logs,
      report: report,
    );
  }

  PracticeSession _toPracticeSession(
    RehearsalSession session,
    PerformanceReport report,
  ) {
    return PracticeSession(
      id: session.sessionId,
      ownerUserId: session.userId,
      isStoredRehearsal: true,
      title: session.speechTitle,
      speechType: session.speechType,
      languageMode: session.languageMode,
      dateTime: session.sessionDate,
      duration: Duration(seconds: session.durationSeconds),
      overallScore: report.overallScore,
      speechAudioIncomplete: report.speechAudioIncomplete,
      numericalOverallScore: report.numericalOverallScore,
      overallScoringPolicyId: report.overallScoringPolicyId,
      postureAcceptableMicroseconds: report.postureAcceptableMicroseconds,
      postureValidMicroseconds: report.postureValidMicroseconds,
      cameraFacingMicroseconds: report.cameraFacingMicroseconds,
      cameraValidMicroseconds: report.cameraValidMicroseconds,
      paceScore: report.paceScore,
      proportionalPaceScore: report.proportionalPaceScore,
      paceScoringPolicyId: report.paceScoringPolicyId,
      fillerScore: report.fillerScore,
      numericalFillerScore: report.numericalFillerScore,
      fillerScoringPolicyId: report.fillerScoringPolicyId,
      postureScore: report.postureScore,
      goodPostureSeconds: report.goodPostureSeconds,
      validPostureSeconds: report.validPostureSeconds,
      cameraFacingSeconds: report.cameraFacingSeconds,
      validFaceAnalysisMilliseconds: report.validFaceAnalysisMilliseconds,
      cameraFramingMilliseconds: report.cameraFramingMilliseconds == null
          ? null
          : Map<String, int>.unmodifiable(report.cameraFramingMilliseconds!),
      monitorPace: session.speakingPaceEnabled,
      monitorFillers: session.fillerWordEnabled,
      monitorBodyLanguage: session.bodyLanguageEnabled,
      monitorCameraAttention: session.cameraAttentionEnabled,
      attentionScore: report.cameraScore,
      fillerCounts: Map<String, int>.unmodifiable(report.fillerCounts),
      coachingTips: List<String>.unmodifiable(report.coachingTips),
      textTranscript: report.textTranscript,
      referenceScript: report.referenceScript,
      referenceDocumentName: report.referenceDocumentName,
      omittedScriptPortions: List<String>.unmodifiable(
        report.omittedScriptPortions,
      ),
      addedTranscriptPortions: List<String>.unmodifiable(
        report.addedTranscriptPortions,
      ),
      differentlyDeliveredPortions: List<String>.unmodifiable(
        report.differentlyDeliveredPortions,
      ),
      totalScriptWords: report.totalScriptWords,
      matchedScriptWords: report.matchedScriptWords,
      scriptComparisonStatus: report.scriptComparisonStatus,
      recommendedPosture: report.recommendedPosture,
      isPrototypeData: report.isPrototypeData,
    );
  }

  void _validateSession(
    RehearsalSession session, {
    bool requireRelationships = true,
  }) {
    _requireId(session.sessionId, 'sessionId');
    _requireId(session.userId, 'userId');
    final speechProfileId = session.speechProfileId;
    if (speechProfileId != null) {
      _requireId(speechProfileId, 'speechProfileId');
    }
    _requireNonNegative(session.targetDurationSeconds, 'target duration');
    _requireNonNegative(session.durationSeconds, 'duration');
    _requireSupportedSpeechType(session.speechType);
    final requiresScript =
        session.speechType == 'Prepared' || session.speechType == 'Persuasive';
    if (requiresScript && speechProfileId == null) {
      throw StorageException(
        '${session.speechType} rehearsals require a reference script',
      );
    }
    if (session.speechType == 'Impromptu' && speechProfileId != null) {
      throw const StorageException(
        'Impromptu rehearsals must not use a reference script',
      );
    }
    if (!requireRelationships) return;

    _requireUser(session.userId);
    if (speechProfileId == null) return;
    final profile = _requireSpeechProfile(speechProfileId);
    if (profile.userId != session.userId) {
      throw StorageException(
        'Rehearsal session ${session.sessionId} and speech profile '
        '${profile.speechProfileId} must belong to the same user',
      );
    }
  }

  void _validateFillerLog(
    FillerWordLog log,
    String expectedSessionId, {
    bool requireExistingSession = true,
  }) {
    _requireId(log.logId, 'logId');
    if (log.sessionId != expectedSessionId) {
      throw const StorageException(
        'A filler log must reference its rehearsal session',
      );
    }
    if (requireExistingSession) _requireSession(log.sessionId);
    _requireNonNegative(log.occurrenceCount, 'occurrence count');
    final positions = log.transcriptOffsets.isNotEmpty
        ? log.transcriptOffsets
        : log.detectedTimes;
    if (log.occurrenceCount != positions.length) {
      throw StorageException(
        'Filler log ${log.logId} has an occurrence count that does not match '
        'its detection positions',
      );
    }
    if ([
      ...log.detectedTimes,
      ...log.transcriptOffsets,
    ].any((time) => time < 0)) {
      throw StorageException(
        'Filler log ${log.logId} contains a negative detection time',
      );
    }
  }

  void _validateReport(PerformanceReport report) {
    _requireId(report.reportId, 'reportId');
    _requireSession(report.sessionId);
    _requireNonNegative(report.totalWords, 'total words');
    final wpm = report.wordsPerMinute;
    if (wpm != null && (!wpm.isFinite || wpm < 0)) {
      throw const StorageException(
        'Words per minute must be finite and nonnegative',
      );
    }
    _requireScore(report.paceScore, 'pace score');
    _requireScore(report.fillerScore, 'filler score');
    _requireProvisionalScore(
      report.numericalFillerScore,
      'numerical filler score',
    );
    if (report.numericalFillerScore != null) {
      final session = _sessions.get(report.sessionId)!;
      final duration = Duration(seconds: session.durationSeconds);
      final fillers = FillerAnalysis.fromTranscript(
        report.textTranscript,
        duration,
      );
      final expected = PerformanceScoring.finalFillerScore(
        fillers,
        duration,
        enabled:
            session.fillerWordEnabled &&
            !session.sessionId.startsWith('initial-') &&
            !report.isPrototypeData,
      );
      if (report.fillerScoringPolicyId != PerformanceScoringPolicy.fillerId ||
          expected == null ||
          report.totalWords !=
              SpeakingPace.fromTranscript(
                report.textTranscript,
                duration,
              ).totalWords ||
          (report.numericalFillerScore! - expected).abs() > 1e-9 ||
          !PerformanceScoring.fillerCountsMatch(
            fillers.counts,
            report.fillerCounts,
          )) {
        throw const StorageException(
          'Numerical filler score must match the final transcript, duration, and current policy',
        );
      }
    }
    _requireScore(report.postureScore, 'posture score');
    _requireScore(report.cameraScore, 'camera score');
    _requireScore(report.overallScore, 'overall score');
    if (report.speechAudioIncomplete == true &&
        (report.wordsPerMinute != null ||
            report.proportionalPaceScore != null ||
            report.numericalFillerScore != null ||
            report.numericalOverallScore != null)) {
      throw const StorageException(
        'Interrupted speech capture cannot produce speech or overall scores',
      );
    }
    _requireProvisionalScore(
      report.numericalOverallScore,
      'numerical overall score',
    );
    if (report.numericalOverallScore != null) {
      final session = _sessions.get(report.sessionId)!;
      if (report.isPrototypeData ||
          report.overallScoringPolicyId != PerformanceScoringPolicy.overallId ||
          _toPracticeSession(
                session,
                report,
              ).performanceScoring.overall.score ==
              null) {
        throw const StorageException(
          'Overall score requires four consistent, policy-compatible components and precise visual evidence',
        );
      }
    }
    _requireProvisionalScore(
      report.proportionalPaceScore,
      'proportional pace score',
    );
    final proportionalPaceScore = report.proportionalPaceScore;
    if (proportionalPaceScore != null) {
      if (report.paceScoringPolicyId != PerformanceScoringPolicy.currentId) {
        throw const StorageException(
          'A new P1 score requires the current pace policy identifier',
        );
      }
      final expected = PerformanceScoring.proportionalPaceScore(wpm);
      if (expected == null || (proportionalPaceScore - expected).abs() > 1e-9) {
        throw const StorageException(
          'Proportional pace score must match the final WPM',
        );
      }
    }
    final postureSeconds = report.goodPostureSeconds;
    if (postureSeconds != null) {
      _requireNonNegative(postureSeconds, 'good-posture duration');
    }
    final cameraSeconds = report.cameraFacingSeconds;
    if (cameraSeconds != null) {
      _requireNonNegative(cameraSeconds, 'camera-facing duration');
    }
    final validPostureSeconds = report.validPostureSeconds;
    if (validPostureSeconds != null) {
      _requireNonNegative(validPostureSeconds, 'valid-posture duration');
      if (postureSeconds != null && postureSeconds > validPostureSeconds) {
        throw const StorageException(
          'Good-posture duration exceeds valid pose coverage',
        );
      }
    }
    // Reading historical records never runs this validation or rewrites them.
    // New writes cannot turn legacy/manual prototype inputs into real scores.
    if (report.paceScore != null ||
        report.fillerScore != null ||
        report.overallScore != null) {
      throw const StorageException(
        'Unvalidated performance scores must be null',
      );
    }
    final validFaceMilliseconds = report.validFaceAnalysisMilliseconds;
    final framing = report.cameraFramingMilliseconds;
    if (framing != null &&
        (framing.keys.any(
              (key) => !const {'tooClose', 'proper', 'tooFar'}.contains(key),
            ) ||
            framing.values.any((value) => value < 0))) {
      throw const StorageException('Invalid camera-framing analysis durations');
    }
    if (validFaceMilliseconds != null) {
      _requireNonNegative(validFaceMilliseconds, 'valid-face duration');
      if (cameraSeconds != null &&
          cameraSeconds * 1000 > validFaceMilliseconds) {
        throw const StorageException(
          'Camera-facing duration exceeds valid face coverage',
        );
      }
    }
    if ((report.cameraScore != null || cameraSeconds != null) &&
        (validFaceMilliseconds == null ||
            validFaceMilliseconds < 3000 ||
            report.cameraScore == null ||
            cameraSeconds == null)) {
      throw const StorageException(
        'Camera-facing results require sufficient valid face evidence',
      );
    }
    if ((report.postureScore != null || postureSeconds != null) &&
        (validPostureSeconds == null || validPostureSeconds < 3)) {
      throw const StorageException(
        'Posture results require at least three seconds of valid pose coverage',
      );
    }
  }

  void _requireSession(String sessionId) {
    if (!_sessions.containsKey(sessionId)) {
      throw StorageException(
        'Referenced rehearsal session does not exist: $sessionId',
      );
    }
  }

  User _requireUser(String userId) {
    final user = _users.get(userId);
    if (user == null) {
      throw StorageException('Referenced user profile does not exist: $userId');
    }
    return user;
  }

  SpeechProfile _requireSpeechProfile(String speechProfileId) {
    final profile = _speechProfiles.get(speechProfileId);
    if (profile == null) {
      throw StorageException(
        'Referenced speech profile does not exist: $speechProfileId',
      );
    }
    return profile;
  }

  void _requireId(String value, String field) {
    if (value.trim().isEmpty) {
      throw StorageException('$field cannot be empty');
    }
  }

  void _requireSupportedSpeechType(String speechType) {
    if (!supportedSpeechTypes.contains(speechType)) {
      throw StorageException(
        'Speech type must be Prepared, Persuasive, or Impromptu',
      );
    }
  }

  void _requireNonNegative(int value, String field) {
    if (value < 0) throw StorageException('$field cannot be negative');
  }

  void _requireScore(int? value, String field) {
    if (value != null && (value < 0 || value > 100)) {
      throw StorageException('$field must be between 0 and 100');
    }
  }

  void _requireProvisionalScore(double? value, String field) {
    if (value != null && (!value.isFinite || value < 0 || value > 100)) {
      throw StorageException('$field must be finite and between 0 and 100');
    }
  }

  int _targetDurationSeconds(String value) {
    final match = RegExp(r'^(\d+)').firstMatch(value);
    if (match == null) return 0;
    return int.parse(match.group(1)!) * 60;
  }

  String _safeIdPart(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

class _PracticeRecords {
  const _PracticeRecords({
    required this.profile,
    required this.session,
    required this.logs,
    required this.report,
  });

  final SpeechProfile? profile;
  final RehearsalSession session;
  final List<FillerWordLog> logs;
  final PerformanceReport report;
}
