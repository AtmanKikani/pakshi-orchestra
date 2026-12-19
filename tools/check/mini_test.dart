// Tiny stand-in for package:test so the render check runs with plain `dart`
// (flutter test would try to compile the audio plugin for the desktop host).
import 'dart:io';

typedef Matcher = bool Function(Object? v);

final Matcher isTrue = (v) => v == true;
Matcher lessThan(num n) => (v) => (v as num) < n;
Matcher closeTo(num x, num d) => (v) => ((v as num) - x).abs() <= d;

int _fails = 0;

void expect(Object? actual, Object? matcher) {
  final ok = matcher is Matcher ? matcher(actual) : actual == matcher;
  if (!ok) throw StateError('expected $matcher, got $actual');
}

void markTestSkipped(String why) => print('  skipped: $why');

void test(String name, void Function() body) {
  try {
    body();
    print('PASS $name');
  } catch (e, st) {
    _fails++;
    print('FAIL $name\n  $e\n$st');
  }
  exitCode = _fails == 0 ? 0 : 1;
}
