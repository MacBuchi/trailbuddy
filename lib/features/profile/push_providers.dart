// Der Push-Schalter dieses Geräts (#34; PilzBuddy #277 als Muster).
//
// **Der Zustand folgt dem ERGEBNIS, nicht dem Wunsch.** Anders als die
// übrigen Schalter im Profil darf dieser nicht sofort umspringen und im
// Hintergrund nachziehen: Beim Einschalten hängt ein Systemdialog
// dazwischen, und wer dort ablehnt, bekommt kein Token. Ein Schalter,
// der dann auf „an" stünde, während nichts registriert ist, wäre eine
// Lüge über den eigenen Zustand — und die teuerste Sorte, weil man sie
// erst merkt, wenn eine erwartete Meldung ausbleibt.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/connectivity.dart';
import '../../core/errors.dart';
import '../../core/push_messaging.dart';
import '../../core/settings.dart';
import '../../data/providers.dart';
import '../../l10n/l10n.dart';

/// Wie lange das Eintragen nach einem 504 wartet, bevor es noch einmal
/// fragt.
const kPushRegisterRetryDelay = Duration(seconds: 2);

/// Bekommt dieses Gerät Benachrichtigungen?
///
/// Die Wahrheit steht in `push_devices`; gemerkt wird lokal nur das
/// Token, das zum Austragen gebraucht wird. Ein zweites „an/aus"-Flag
/// liefe beim ersten Abmelden auseinander.
class PushEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(settingsProvider).pushToken != null;

  /// Schaltet um und meldet zurück, was daraus geworden ist: `null` bei
  /// Erfolg, sonst ein Satz für die Nutzerin.
  Future<String?> set(AppLocalizations l, bool value) async {
    final settings = ref.read(settingsProvider);
    if (!value) {
      final token = settings.pushToken;
      state = false;
      await settings.setPushToken(null);
      await settings.setPushLocale(null);
      if (token == null) return null;
      try {
        await ref.read(pushRepositoryProvider).unregister(token);
      } catch (e, stackTrace) {
        // Der Schalter steht schon auf „aus", und lokal ist das Token
        // weg — die verwaiste Zeile räumt der Versender beim nächsten
        // „unregistered" von FCM ab. Kein Grund, die Nutzerin mit einem
        // Fehler zu behelligen, den sie nicht beheben kann.
        logError('Push-Gerät austragen', e, stackTrace);
      }
      return null;
    }

    final result = await ref.read(pushTokenProvider)();
    final token = result.token;
    if (token == null) {
      state = false;
      if (result.unavailable) {
        return l.pushUnavailable;
      }
      // **Push ist ein reiner ONLINE-Weg.** Ohne Verbindung gibt es kein
      // Token, und das ist keine Fehlfunktion — aber der Satz muss den
      // richtigen Grund nennen. Wer im Funkloch „nicht erlaubt" liest,
      // sucht in den Android-Einstellungen nach einem Schalter, der dort
      // längst richtig steht.
      if (result.denied) {
        return l.pushDenied;
      }
      return ref.read(noConnectivityProvider) ? l.pushOffline : l.pushFailed;
    }
    final locale = pushLocaleOf(Locale(l.localeName));
    final repo = ref.read(pushRepositoryProvider);
    try {
      try {
        await repo.register(token, locale: locale);
      } catch (e) {
        // Ein 504 des Gateways ist ein Moment, kein Zustand (#682: zwei
        // Fehlschläge in W49, je ein Upsert einer Zeile). Einmal nach
        // [kPushRegisterRetryDelay] noch einmal, bevor der Schalter
        // zurückspringt.
        if (!looksLikeGatewayTimeout(e)) rethrow;
        await Future<void>.delayed(kPushRegisterRetryDelay);
        await repo.register(token, locale: locale);
      }
    } catch (e, stackTrace) {
      logError('Push-Gerät eintragen', e, stackTrace);
      state = false;
      return friendlyError(l, e);
    }
    await settings.setPushToken(token);
    await settings.setPushLocale(locale);
    state = true;
    return null;
  }

  /// Trägt dieses Gerät mit der Sprache [locale] neu ein, wenn es mit
  /// einer anderen in `push_devices` steht (Patch 027, #209) — nach dem
  /// Umschalten im Profil, nach einem Sprachwechsel des Geräts und einmal
  /// nach dem Update auf 0.119, das die Spalte erst schreibt.
  ///
  /// Still: Ohne Netz oder Sitzung bleibt der Merker alt, und der nächste
  /// Start versucht es wieder. Bis dahin kommen Meldungen in der alten
  /// Sprache — kein Grund, jemanden mit einem Fehler zu behelligen.
  Future<void> syncLocale(String locale) async {
    final settings = ref.read(settingsProvider);
    final token = settings.pushToken;
    if (token == null || settings.pushLocale == locale) return;
    try {
      await ref.read(pushRepositoryProvider).register(token, locale: locale);
      await settings.setPushLocale(locale);
    } catch (e, stackTrace) {
      if (worthReporting(e)) logError('Push-Sprache nachtragen', e, stackTrace);
    }
  }

  /// „Schick mir einmal eine." Der Beweis, dass die Leitung trägt —
  /// ohne ihn müsste man auf eine echte Meldung eines Buddys warten, um
  /// zu merken, dass etwas klemmt.
  Future<String?> sendTest(AppLocalizations l) async {
    final token = ref.read(settingsProvider).pushToken;
    if (token == null) return l.pushNotRegistered;
    try {
      await ref.read(pushRepositoryProvider).sendTest(token);
      return null;
    } catch (e, stackTrace) {
      logError('Push-Testnachricht', e, stackTrace);
      return friendlyError(l, e);
    }
  }
}

/// Die Sprache der Meldungen für eine Sprache der App: Englisch nur,
/// wenn die App englisch läuft — alles andere bekommt Deutsch wie die
/// Oberfläche (`resolveAppLocale`).
String pushLocaleOf(Locale locale) => locale.languageCode == 'en' ? 'en' : 'de';

final pushEnabledProvider = NotifierProvider<PushEnabledNotifier, bool>(
  PushEnabledNotifier.new,
);
