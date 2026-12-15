import 'dart:io';

import 'package:executor_lib/executor_lib.dart' show CancellationException;
import 'package:flutter_test/flutter_test.dart';
import 'package:trailbuddy/core/errors.dart';

// #351: Nur ein abgebrochener Kachel-Auftrag gilt als behandelt — sonst
// warf der Browser ihn als „Uncaught Error" in die Konsole. Alles andere
// bleibt bei der Standardbehandlung.
void main() {
  final reported = <Object>[];
  setUp(() {
    reported.clear();
    setErrorSink((context, error, stack) => reported.add(error));
  });
  tearDown(() => setErrorSink(null));

  test('CancellationException ist behandelt und wird nicht gemeldet', () {
    expect(
      handleUncaughtError(CancellationException(), StackTrace.empty),
      isTrue,
    );
    expect(reported, isEmpty);
  });

  test('ein echter Fehler wird gemeldet und nicht verschluckt', () {
    final error = StateError('kaputt');
    expect(handleUncaughtError(error, StackTrace.empty), isFalse);
    expect(reported, [error]);
  });

  test('ohne Sitzung wird weder gemeldet noch verschluckt', () {
    expect(
      handleUncaughtError(const NotSignedInException(), StackTrace.empty),
      isFalse,
    );
    expect(reported, isEmpty);
  });

  // #648: Integrationstests (`integration_test/`) starten `main()` gegen
  // das Live-Projekt; ihre Fehlschläge standen im Wochenbericht.
  group('Testläufe melden nicht', () {
    test('eine Test-Binding meldet nicht', () {
      expect(
        reportsFromBinding(TestWidgetsFlutterBinding.ensureInitialized()),
        isFalse,
      );
    });

    test('main fragt die Binding vor Sink und Abbruchgründen', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main, matches(RegExp(r'reportsHere\s*=\s*reportsFromBinding\(')));
      // Beide Meldewege hängen an derselben Bedingung.
      expect(RegExp(r'if\s*\(\s*reportsHere\s*\)').allMatches(main).length, 2);
      expect(main, isNot(contains('if (!kIsWeb || reportsFromHost')));
    });
  });
}
