import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/app_theme.dart';
import 'core/backup_exclusions.dart';
import 'features/map/host_requests.dart' show installNativeHostCounter;
import 'core/errors.dart';
import 'core/settings.dart';
import 'core/stall_watch.dart';
import 'core/supabase_config.dart';
import 'data/error_report_repository.dart';
import 'data/exit_info_repository.dart';
import 'data/exit_reporting.dart';
import 'features/friends/invite_link.dart';
import 'features/rides/ride_service.dart';
import 'core/platform_support.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Nur mit --dart-define=STALL_WATCH=true (Dev-App, #356): misst Hänger.
  StallWatch.start();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );

  final reports = ErrorReportRepository(Supabase.instance.client);
  // Absichtlich ohne await: das Melden darf den Programmfluss weder
  // aufhalten noch scheitern lassen. Fehler beim Melden werden geschluckt —
  // sie hier zu loggen wäre eine Endlosschleife.
  //
  // Im Web nur, wenn die App NICHT von der eigenen Maschine kommt
  // ([reportsFromHost]) — sonst schreiben Testläufe in die echte Tabelle.
  // Ein Integrationstest bringt seine eigene Binding mit
  // ([reportsFromBinding]) und meldet ebenso wenig.
  final reportsHere =
      reportsFromBinding(WidgetsBinding.instance) &&
      (!kIsWeb || reportsFromHost(Uri.base.host));
  if (reportsHere) {
    setErrorSink((context, error, stackTrace) {
      reports.report(context, error, stackTrace).catchError((Object _) {});
    });
  }

  // Warum die App beim letzten Mal beendet wurde (#40): ANR, Absturz,
  // Speichermangel aus Androids eigener Historie, nachträglich gemeldet.
  // Ohne await und ohne Wirkung auf den Start; auf Web und Android < 11
  // liefert die Historie nichts. Dieselbe Bedingung wie der Sink oben —
  // ein Testlauf von der eigenen Maschine schreibt nichts.
  if (reportsHere) {
    unawaited(
      ExitReporter(
        exits: ExitInfoRepository(),
        reports: reports,
      ).reportPending(),
    );
  }

  // Auch nicht gefangene Fehler melden. Android Vitals sieht davon nur die
  // Play-Installationen; Web und die GitHub-APK bleiben sonst blind.
  //
  // `worthReporting` siebt vorher aus, was hier regelmäßig landet, ohne dass
  // etwas kaputt ist (Abfragen nach dem Abmelden, fehlender Empfang) — dann
  // auch nicht ins Log: Bei Hunderten Fällen pro Woche wäre es dort genauso
  // Rauschen wie in der Datenbank. Nur diese globalen Handler filtern; ein
  // `logError` mit eigenem Kontext meldet weiterhin alles.
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    previousOnError?.call(details);
    if (worthReporting(details.exception)) {
      logError('Flutter-Fehler', details.exception, flutterErrorStack(details));
    }
  };
  WidgetsBinding.instance.platformDispatcher.onError = handleUncaughtError;

  // Vor runApp, damit die Einstellungen schon im ersten Frame gelten. Der
  // Aufruf liest eine kleine lokale Datei — er darf den Start aufhalten,
  // ein sichtbares Umschalten nicht.
  final settings = PrefsSettings(await SharedPreferences.getInstance());

  // Der Port, über den das Service-Isolate der Fahrt seine Messpunkte
  // an die Karte meldet (#28). Ohne diese Zeile ist die Rückrichtung
  // stumm — PilzBuddy #465. `test/rides/ride_live_bridge_test.dart`
  // prüft, dass sie hier steht.
  initRideCommunication();
  // Fahrten, Korb und Zwischenspeicher nie in die iCloud-Sicherung (#644);
  // auf Android tun das die Backup-Regeln im Manifest.
  unawaited(excludeFromCloudBackup());
  // Was MapLibre selbst beim Kartenhost holt, zählen (#644, nur iOS-Debug);
  // vor der ersten Karte, deshalb abgewartet.
  await installNativeHostCounter();

  // Eine gescannte Einladung (#502): Android schickt die Adresse als Intent,
  // der Browser hat sie in Uri.base. Vor runApp, damit der Router beim ersten
  // Aufbau weiß, wohin er soll. Ohne Kanal oder ohne Link startet die App
  // ganz normal auf der Karte.
  if (kIsWeb) {
    launchLink = Uri.base;
  } else if (hasAndroidChannels) {
    try {
      launchLink = await AppLinks().getInitialLink();
    } catch (_) {
      // Der Kanal antwortet nicht (Plugin nicht registriert): die Einladung
      // ist dann einfach nicht da, die App öffnet die Karte.
    }
  }

  registerFontLicenses();

  runApp(
    ProviderScope(
      overrides: [settingsProvider.overrideWithValue(settings)],
      child: const TrailBuddyApp(),
    ),
  );
}
