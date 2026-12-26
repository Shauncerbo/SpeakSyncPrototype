abstract final class HiveBoxNames {
  static const users = 'users';
  static const appPreferences = 'appPreferences';
  static const speechProfiles = 'speechProfiles';
  static const rehearsalSessions = 'rehearsalSessions';
  static const fillerWordLogs = 'fillerWordLogs';
  static const performanceReports = 'performanceReports';
  static const applicationMetadata = 'applicationMetadata';

  static const legacyUsers = 'usersBox';
}

abstract final class StorageMetadataKeys {
  static const demoDataSeeded = 'demoDataSeededV1';
  static const legacyUsersMigrated = 'legacyUsersMigratedV1';
  static const keepSignedIn = 'keepSignedInV1';
  static String welcomePending(String userId) => 'welcomePendingV1::$userId';
  static String preferredName(String userId) => 'preferredNameV1::$userId';
  static String privacyAcceptance(String userId) =>
      'privacyAcceptanceV1::$userId';
  static const tutorialCompletedPrefix = 'tutorialCompletedV1';

  static String tutorialCompleted(String userId) =>
      '$tutorialCompletedPrefix::$userId';
}

abstract final class AppUserIds {
  static const demo = 'demo-user';
}
