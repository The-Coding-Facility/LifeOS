import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_daily_report/lifeos_daily_report.dart';
import 'package:lifeos_dashboard/lifeos_dashboard.dart';
import 'package:lifeos_finance/lifeos_finance.dart';
import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';
import 'package:lifeos_habits/lifeos_habits.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';
import 'package:lifeos_learning/lifeos_learning.dart';
import 'package:lifeos_notes/lifeos_notes.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_projects/lifeos_projects.dart';
import 'package:lifeos_security/lifeos_security.dart';
import 'package:lifeos_sport/lifeos_sport.dart';
import 'package:lifeos_sync/lifeos_sync.dart';
import 'package:lifeos_tags/lifeos_tags.dart';
import 'package:lifeos_tasks/lifeos_tasks.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'alarms/alarm_extras.dart';
import 'alarms/alarm_platforms.dart';
import 'alarms/alarm_scheduler.dart';
import 'appearance.dart';
import 'devices/lan_discovery.dart';
import 'backup/auto_backup_scheduler.dart';
import 'google/google_platform.dart';
import 'version.dart';
import 'reminders/reminder_service.dart';
import 'reminders/reminder_sinks.dart';
import 'screen_off.dart';

/// Alle Dienste, die beim Start einmal erzeugt werden.
class AppServices {
  AppServices._({
    required this.database,
    required this.recorder,
    required this.lock,
    required this.sync,
    required this.tasks,
    required this.notes,
    required this.tags,
    required this.events,
    required this.finance,
    required this.dailyReports,
    required this.habits,
    required this.projects,
    required this.ingredients,
    required this.recipes,
    required this.shopping,
    required this.learning,
    required this.sport,
    required this.alarms,
    required this.toneResolver,
    required this.alarmScheduler,
    required this.ringEffects,
    required this.discovery,
    required this.conflicts,
    required this.mealPlan,
    required this.dashboard,
    required this.reminders,
    required this.google,
    required this.googleScheduler,
    required this.backup,
    required this.autoBackup,
    required this.autoBackupScheduler,
    required this.trash,
    required this.appearance,
    required this.screenOff,
  });

  final LifeosDatabase database;
  final ChangeRecorder recorder;
  final AppLockController lock;
  final SyncService sync;
  final TaskRepository tasks;
  final NoteRepository notes;
  final TagRepository tags;
  final EventRepository events;
  final FinanceRepository finance;
  final DailyReportRepository dailyReports;
  final HabitRepository habits;
  final ProjectRepository projects;
  final IngredientRepository ingredients;
  final RecipeRepository recipes;
  final ShoppingRepository shopping;
  final LearningRepository learning;
  final SportRepository sport;
  final AlarmRepository alarms;
  final ToneResolver toneResolver;

  /// `null`, wenn diese Plattform keine Wecker kann (z. B. iOS ohne Build).
  final AlarmScheduler? alarmScheduler;
  final RingEffects? ringEffects;

  /// Finden im WLAN; läuft im Hintergrund, Fehler stören den Sync nicht.
  final LanDiscovery discovery;
  final ConflictRepository conflicts;
  final MealPlanRepository mealPlan;
  final DashboardRepository dashboard;

  /// `null`, wenn die Plattform keine Benachrichtigungen kann oder das
  /// Einrichten fehlschlug. Die App läuft dann ohne Erinnerungen.
  final ReminderService? reminders;

  /// Abgleich mit Google Kalender; ohne Einrichtung untätig.
  final GoogleCalendarSync google;
  final GoogleSyncScheduler googleScheduler;

  /// Sicherungen; die automatische nur am PC.
  final BackupService backup;
  final AutoBackup? autoBackup;
  final AutoBackupScheduler? autoBackupScheduler;
  final TrashRepository trash;

  /// Hell/Dunkel dieses Geräts, beim Start gelesen.
  final AppearanceStore appearance;

  /// „Display aus“; endet, wenn ein Wecker leuchtet oder klingelt.
  final ScreenOffController screenOff;

  /// Öffnet die verschlüsselte Datenbank und baut die Dienste auf.
  static Future<AppServices> open() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, 'lifeos.db'));

    final keyStore = DatabaseKeyStore();
    var key = await keyStore.read();
    if (key == null) {
      if (await file.exists()) {
        throw StateError(
          'Die Datenbank existiert, aber ihr Schlüssel fehlt im Schlüsselspeicher. '
          'Die Daten lassen sich nur aus einem Backup oder über ein gekoppeltes Gerät '
          'wiederherstellen. Die Datei wurde nicht verändert: ${file.path}',
        );
      }
      key = await keyStore.create();
    }

    final database = LifeosDatabase(openEncryptedDatabase(file, key));
    final recorder = await ChangeRecorder.open(database);
    final lock = AppLockController(store: SecurityStore(LocalMetaStore(database)));
    await lock.init();

    BlobCipher? fileCipher;
    try {
      fileCipher = AesGcmBlobCipher(await FileKeyStore().readOrCreate());
    } on Object catch (error, stackTrace) {
      // Ohne Schlüsselspeicher bleiben Bilder unverschlüsselt im App-Ordner.
      debugPrint('Datei-Schlüssel nicht verfügbar: $error\n$stackTrace');
    }
    final files = BlobStore(Directory(p.join(directory.path, 'files')), cipher: fileCipher);
    final sync = await SyncService.create(
      db: database,
      recorder: recorder,
      platform: Platform.operatingSystem,
      defaultName: _defaultDeviceName(),
      blobs: files,
    );
    await sync.start();
    final discovery = LanDiscovery(sync);
    unawaited(discovery.start().catchError((Object error) => debugPrint('mDNS nicht verfügbar: $error')));

    final events = EventRepository(database, recorder);
    final finance = FinanceRepository(database, recorder);
    await finance.generateDueRecurring();

    FlutterLocalNotificationsPlugin? notifications;
    try {
      notifications = await initNotifications();
    } on Object catch (error, stackTrace) {
      debugPrint('Benachrichtigungen sind nicht verfügbar: $error\n$stackTrace');
    }

    ReminderService? reminders;
    if (notifications != null) {
      try {
        reminders = ReminderService(
          events: events.watchAll(),
          deviceId: recorder.deviceId,
          sink: createReminderSink(notifications),
        )..start();
      } on Object catch (error, stackTrace) {
        debugPrint('Erinnerungen sind nicht verfügbar: $error\n$stackTrace');
      }
    }

    final alarms = AlarmRepository(database, recorder, files);
    final toneResolver = ToneResolver(alarms);
    AlarmScheduler? alarmScheduler;
    try {
      final AlarmPlatform? platform = Platform.isAndroid
          ? await AndroidAlarmPlatform.create(notifications, toneResolver)
          : Platform.isWindows
              ? WindowsAlarmPlatform(notifications, toneResolver)
              : null;
      if (platform != null) {
        alarmScheduler = AlarmScheduler(
          repository: alarms,
          deviceId: recorder.deviceId,
          platform: platform,
          refresh: sync.states.where((state) => state.phase == SyncPhase.synced),
          onTones: (tones) => toneResolver.tones = tones,
        )..start();
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Wecker sind nicht verfügbar: $error\n$stackTrace');
    }
    final ringEffects = alarmScheduler == null ? null : RingEffects(alarmScheduler.ringing);
    final screenOff = ScreenOffController(
      control: Platform.isAndroid || Platform.isIOS ? const DeviceScreenControl() : const NoScreenControl(),
      ringing: alarmScheduler?.ringing,
    );
    final appearance = await AppearanceStore.load(LocalMetaStore(database));

    final google = GoogleCalendarSync(
      store: GoogleStore(database, recorder),
      events: events,
      tokens: SecureGoogleTokenStore(),
      http: IoGoogleHttp(),
    );
    try {
      await google.init();
    } on Object catch (error, stackTrace) {
      // Ein Problem mit Google darf den Start nie verhindern.
      debugPrint('Google-Status nicht lesbar: $error\n$stackTrace');
    }
    final googleScheduler = GoogleSyncScheduler(google)..start();

    final backup = BackupService(database, files, appVersion: appVersion);
    final autoBackup = Platform.isWindows
        ? AutoBackup(backup, SecureSecretValueStore('lifeos_backup_password_v1'))
        : null;
    final autoBackupScheduler = autoBackup == null ? null : (AutoBackupScheduler(autoBackup)..start());

    return AppServices._(
      database: database,
      recorder: recorder,
      lock: lock,
      sync: sync,
      tasks: TaskRepository(database, recorder),
      notes: NoteRepository(database, recorder),
      tags: TagRepository(database, recorder),
      events: events,
      finance: finance,
      dailyReports: DailyReportRepository(database, recorder),
      habits: HabitRepository(database, recorder),
      projects: ProjectRepository(database, recorder),
      ingredients: IngredientRepository(database, recorder),
      recipes: RecipeRepository(database, recorder, files: files),
      shopping: ShoppingRepository(database, recorder, finance),
      learning: LearningRepository(database, recorder),
      sport: SportRepository(database, recorder),
      alarms: alarms,
      toneResolver: toneResolver,
      alarmScheduler: alarmScheduler,
      ringEffects: ringEffects,
      discovery: discovery,
      conflicts: ConflictRepository(database, recorder),
      mealPlan: MealPlanRepository(database, recorder),
      dashboard: DashboardRepository(database, recorder),
      reminders: reminders,
      google: google,
      googleScheduler: googleScheduler,
      backup: backup,
      autoBackup: autoBackup,
      autoBackupScheduler: autoBackupScheduler,
      trash: TrashRepository(database, recorder),
      appearance: appearance,
      screenOff: screenOff,
    );
  }

  static String _defaultDeviceName() {
    if (Platform.isAndroid) return 'Android-Handy';
    if (Platform.isIOS) return 'iPhone';
    try {
      return Platform.localHostname;
    } on Object {
      return 'PC';
    }
  }
}
