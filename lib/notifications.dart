import 'dart:convert';
import 'package:alarm/alarm.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'ui.dart';
import 'medicine_schedule.dart';

typedef Dose = Map<String, dynamic>;

class Reminders {
  static bool ready = false;
  static Future<void>? _initializing;
  static Future<void> init() async {
    if (ready) return;
    final pending = _initializing ??= _initAlarm();
    try {
      await pending;
    } finally {
      if (identical(_initializing, pending)) _initializing = null;
    }
  }

  static Future<void> _initAlarm() async {
    await Alarm.init();
    ready = true;
  }

  static Future<bool> permission() async {
    await init();
    final notifications = await Permission.notification.request();
    final exact = await Permission.scheduleExactAlarm.request();
    // Full-screen access is optional: sound still works without it.
    return notifications.isGranted && exact.isGranted;
  }

  static Future<bool> allowed() async =>
      await Permission.notification.isGranted &&
      await Permission.scheduleExactAlarm.isGranted;

  static String enabledKey(String uid) => 'sv.alarms.enabled.$uid';
  static String queuePrefix(String uid) => 'sv.dose.queue.$uid.';
  static Future<bool> enabled(String uid) async =>
      (await SharedPreferences.getInstance()).getBool(enabledKey(uid)) ?? false;

  static Future<void> enable(String uid) async {
    if (!await permission()) {
      throw StateError('Allow notifications and Alarms & reminders first.');
    }
    await (await SharedPreferences.getInstance()).setBool(enabledKey(uid), true);
  }

  static Dose? payload(AlarmSettings alarm) {
    try {
      return Map<String, dynamic>.from(jsonDecode(alarm.payload ?? ''));
    } catch (_) {
      return null;
    }
  }


  // Appointment IDs use a separate range from medicine dose IDs.
  static int appointmentId(int id) {
    if (id < 1 || id >= 1000000000) {
      throw StateError('Appointment ID is outside the supported range.');
    }
    return 1000000000 + id;
  }

  static Future<void> cancelAppointment(int id) async {
    await init();
    final alarmId = appointmentId(id);
    if ((await Alarm.getAlarms()).any((a) => a.id == alarmId)) {
      await Alarm.stop(alarmId);
    }
  }

  static DateTime appointmentReminderTime(Dose row) {
    return DateTime.parse(row['scheduled_at'] as String).toLocal()
        .subtract(Duration(minutes: (row['reminder_minutes'] as int?) ?? 0));
  }

  static Future<bool> scheduleAppointment(Dose row) async {
    await init();
    final when = appointmentReminderTime(row);
    if (!when.isAfter(DateTime.now())) return false;
    if (!await allowed() && !await permission()) return false;
    final id = appointmentId(row['id'] as int);
    return Alarm.set(alarmSettings: AlarmSettings(
      id: id,
      dateTime: when,
      assetAudioPath: null,
      loopAudio: true,
      vibrate: true,
      androidFullScreenIntent: true,
      androidStopAlarmOnTermination: false,
      allowSameSecondScheduling: true,
      allowAlarmOverlap: false,
      androidAlarmClock: true,
      volumeSettings: VolumeSettings.fixed(),
      notificationSettings: const NotificationSettings(
        title: 'SmartVeda appointment alarm',
        body: 'Open SmartVeda for your appointment.',
        stopButton: 'Stop alarm',
        androidStopAlarmOnDismiss: false,
      ),
      payload: jsonEncode({
        'kind': 'appointment',
        'user_id': row['user_id'],
        'scheduled_at': row['scheduled_at'],
      }),
    ));
  }

  static Future<void> ringAt(Dose row, DateTime when) async {
    await init();
    final id = row['id'] as int;
    if (id < 1 || id >= 1000000000) throw StateError('Medicine alarm ID outside supported range.');
    final ok = await Alarm.set(alarmSettings: AlarmSettings(
      id: id,
      dateTime: when,
      assetAudioPath: null, // Android default alarm sound.
      loopAudio: true,
      vibrate: true,
      androidFullScreenIntent: true,
      androidStopAlarmOnTermination: false,
      allowSameSecondScheduling: true,
      allowAlarmOverlap: false,
      androidAlarmClock: true,
      androidSnoozeDuration: const Duration(minutes: 10),
      volumeSettings: VolumeSettings.fixed(),
      notificationSettings: const NotificationSettings(
        title: 'SmartVeda medicine alarm',
        body: 'Open SmartVeda to record your dose.',
        stopButton: 'Stop sound',
        androidSnoozeButton: 'Snooze 10 min',
        androidStopAlarmOnDismiss: false,
      ),
      // Native payload is private app data; notification text stays generic.
      payload: jsonEncode({'id':row['id'], 'user_id':row['user_id'], 'medicine_name':row['medicine_name'], 'dose':row['dose'], 'scheduled_at':row['scheduled_at']}),
    ));
    if (!ok) throw StateError('Android did not schedule the alarm.');
  }

  // Recurrence-aware future occurrences. Custom dates are explicit.
  // Re-opening the app extends the schedule. Existing snoozes are preserved.
  static Future<void> schedule(String uid, Dose medicine) async {
    await init();
    if (!await allowed()) throw StateError('Alarm permissions denied.');
    final db = Supabase.instance.client;
    final now = DateTime.now();
    final active = await Alarm.getAlarms();
    for (final when in nextAlarms(medicine, now)) {
      final date = dayKey(when);
      final scheduledAt = when.toUtc().toIso8601String();
      await db.from('medicine_doses').upsert({
        'user_id': uid, 'medicine_id': medicine['id'],
        'medicine_name': medicine['name'], 'dose': medicine['dose'],
        'units_per_dose': medicine['units_per_dose'] ?? 1,
        'day': date, 'scheduled_at': scheduledAt,
      }, onConflict: 'user_id,medicine_id,scheduled_at', ignoreDuplicates: true);
      final row = await db.from('medicine_doses').select()
          .eq('user_id', uid).eq('medicine_id', medicine['id'])
          .eq('scheduled_at', scheduledAt).single();
      if (row['status'] != 'pending') continue;
      if (await queuedStatus(uid,row['id'] as int) != null) continue;
      final id = row['id'] as int;
      if (active.any((a) => a.id == id)) continue;
      final due = DateTime.parse(row['scheduled_at'] as String).toLocal();
      if (due.isAfter(DateTime.now())) await ringAt(row, due);
    }
  }

  static Future<void> cancelMedicine(String uid, int medicineId) async {
    await init();
    final db = Supabase.instance.client;
    final rows = await db.from('medicine_doses').select('id')
        .eq('user_id', uid).eq('medicine_id', medicineId)
        .eq('status', 'pending').gt('scheduled_at', DateTime.now().toUtc().toIso8601String());
    final active = await Alarm.getAlarms();
    final ids = rows.map((row)=>row['id'] as int).toSet();
    for (final alarm in active) {
      if (ids.contains(alarm.id)) await Alarm.stop(alarm.id);
    }
    await db.from('medicine_doses').delete()
        .eq('user_id', uid).eq('medicine_id', medicineId)
        .eq('status', 'pending').gt('scheduled_at', DateTime.now().toUtc().toIso8601String());
  }

  static Future<void> cancelAll() async {
    await init();
    await Alarm.stopAll();
  }

  // Offline-safe response outbox. Only IDs, status and timestamp are stored.
  // Keep the entry until Supabase confirms the update.
  static Future<void> record(String uid, int id, String status) async {
    if (status != 'taken' && status != 'skipped') {
      throw ArgumentError('Invalid dose status');
    }
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString('${queuePrefix(uid)}$id', jsonEncode({
      'status': status, 'recorded_at': DateTime.now().toUtc().toIso8601String(),
    }));
    if (!ok) throw StateError('Unable to save response on this device.');
    await Alarm.stop(id);
  }

  static Future<int> flush(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final db = Supabase.instance.client;
    final keys = prefs.getKeys().where((k) => k.startsWith(queuePrefix(uid))).toList();
    for (final key in keys) {
      final raw = prefs.getString(key);
      if (raw == null) continue;
      final id = int.parse(key.substring(queuePrefix(uid).length));
      try {
        final data = Map<String,dynamic>.from(jsonDecode(raw));
        final result = await db.from('medicine_doses').update(data)
            .eq('user_id', uid).eq('id', id).select('id').maybeSingle();
        if (result != null && prefs.getString(key) == raw) await prefs.remove(key);
      } catch (_) {
        // Still offline or server refused: keep the unsent response.
      }
    }
    return prefs.getKeys().where((k) => k.startsWith(queuePrefix(uid))).length;
  }

  static Future<String?> queuedStatus(String uid, int id) async {
    final raw = (await SharedPreferences.getInstance()).getString('${queuePrefix(uid)}$id');
    if (raw == null) return null;
    return (jsonDecode(raw) as Map)['status'] as String?;
  }
}
