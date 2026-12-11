import 'package:flutter_test/flutter_test.dart';
import 'package:smartveda/ui.dart';

void main() {
  test('Greeting follows the local time', () {
    expect(greeting(DateTime(2026, 12, 9, 8)), 'Good morning,');
    expect(greeting(DateTime(2026, 12, 9, 14)), 'Good afternoon,');
    expect(greeting(DateTime(2026, 12, 9, 19)), 'Good evening,');
  });
  test('Day keys use ISO date format', () {
    expect(dayKey(DateTime(2026, 2, 3)), '2026-02-03');
  });
}
