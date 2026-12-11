import 'package:flutter_test/flutter_test.dart';
import 'package:smartveda/medicine_report.dart';

void main() {
  final now = DateTime.utc(2026, 12, 11, 9);
  test('Past unanswered dose is unconfirmed, not skipped', () {
    expect(doseStatus({'status':'pending','scheduled_at':'2026-12-11T08:00:00Z'},now), 'Unconfirmed');
  });
  test('Future dose is scheduled', () {
    expect(doseStatus({'status':'pending','scheduled_at':'2026-12-11T10:00:00Z'},now), 'Scheduled');
  });
  test('Patient response is retained', () {
    expect(doseStatus({'status':'taken'},now), 'Taken');
    expect(doseStatus({'status':'skipped'},now), 'Skipped');
  });
}
