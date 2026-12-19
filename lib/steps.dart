import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:permission_handler/permission_handler.dart';

class StepTracker extends ChangeNotifier {
  final String userId;
  StepTracker(this.userId);

  final Health health = Health();
  final types = [HealthDataType.STEPS];
  final permissions = [HealthDataAccess.READ];

  int? count;
  DateTime? recordedDate;
  bool connecting = false;
  bool connected = false;
  bool disposed = false;
  String status = 'Synchronising phone steps...';

  void notify() {
    if (!disposed) notifyListeners();
  }

  int? get todayCount {
    final now = DateTime.now();
    final day = recordedDate;
    if (day == null || day.year != now.year ||
        day.month != now.month || day.day != now.day) return null;
    return count;
  }

  Future<void> connect({bool requestPermission = false}) async {
    if (connecting || disposed) return;
    connecting = true;
    notify();
    try {
      await health.configure();
      if (disposed) return;
      if (requestPermission) {
        await Permission.activityRecognition.request();
      }
      if (disposed) return;
      bool allowed = await health.hasPermissions(
        types, permissions: permissions,
      ) ?? false;
      if (!allowed && requestPermission && !disposed) {
        allowed = await health.requestAuthorization(
          types, permissions: permissions,
        );
      }
      if (disposed) return;
      connected = allowed;
      if (!allowed) {
        count = null;
        recordedDate = null;
        status = 'Allow Health Connect to read steps';
        return;
      }
      final now = DateTime.now();
      final midnight = DateTime(now.year, now.month, now.day);
      final steps = await health.getTotalStepsInInterval(midnight, now);
      if (disposed) return;
      if (steps != null) {
        count = steps;
        recordedDate = now;
        status = 'Health Connect steps synchronised';
      } else {
        status = todayCount == null
            ? 'No step total available yet'
            : 'Last synced steps — refresh pending';
      }
    } catch (e) {
      if (disposed) return;
      status = 'Health Connect unavailable — check access and updates';
      if (todayCount != null) {
        status = 'Last synced steps — unable to refresh';
      }
      debugPrint('Health Connect error: $e');
    } finally {
      connecting = false;
      notify();
    }
  }

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}
