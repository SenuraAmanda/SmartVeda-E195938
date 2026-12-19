import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'ui.dart';
import 'notifications.dart';

String doseStatus(Map<String,dynamic> row, DateTime now) {
  if (row['status'] == 'taken') return 'Taken';
  if (row['status'] == 'skipped') return 'Skipped';
  final due = DateTime.parse(row['scheduled_at'] as String);
  return due.isAfter(now) ? 'Scheduled' : 'Unconfirmed';
}

class MedicineReport extends StatefulWidget {
  const MedicineReport({super.key, required this.patientId,
    required this.patientName, this.editable = false});
  final String patientId, patientName;
  final bool editable;
  @override
  State<MedicineReport> createState() => _MedicineReportState();
}

class _MedicineReportState extends State<MedicineReport> {
  final db = Supabase.instance.client;
  List<Dose> rows = [];
  int days = 7, pendingSync = 0;
  bool busy = true;
  String? error;

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    if (!mounted) return;
    setState(() { busy = true; error = null; rows = []; });
    try {
      if (widget.editable) pendingSync = await Reminders.flush(widget.patientId);
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day - days + 1);
      final result = await db.from('medicine_doses').select()
          .eq('user_id', widget.patientId)
          .gte('scheduled_at', start.toUtc().toIso8601String())
          .lte('scheduled_at', now.toUtc().toIso8601String())
          .order('scheduled_at', ascending: false);
      if (mounted) setState(() => rows = List<Dose>.from(result));
    } catch (_) {
      if (mounted) setState(() => error = 'Cannot load report. Check connection or patient permission.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> record(Dose row, String status) async {
    if (!widget.editable || busy) return;
    setState(() => busy = true);
    try {
      await Reminders.record(widget.patientId, row['id'] as int, status);
      if (mounted) message(context, 'Response saved on this device.');
      await load();
    } catch (_) {
      if (mounted) message(context, 'Could not complete the response. Check alarm and storage permissions.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget countCard(String label, int value, Color color) => Expanded(
    child: Panel(padding: const EdgeInsets.all(12), child: Column(children: [
      Text('$value', style: TextStyle(color: color, fontSize: 27, fontWeight: FontWeight.bold)),
      Text(label, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
    ])),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final taken = rows.where((r) => doseStatus(r, now) == 'Taken').length;
    final skipped = rows.where((r) => doseStatus(r, now) == 'Skipped').length;
    final unconfirmed = rows.length - taken - skipped;
    final ratio = rows.isEmpty ? 0.0 : taken / rows.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.editable ? 'My medicine report' : 'Medicine report'), actions: [
        IconButton(onPressed: busy ? null : load, icon: const Icon(Icons.refresh)),
      ]),
      body: RefreshIndicator(onRefresh: load, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20), children: [
          SectionTitle(widget.patientName, 'Self-reported dose history'),
          const SizedBox(height: 16),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 1, label: Text('Today')),
              ButtonSegment(value: 7, label: Text('7 days')),
              ButtonSegment(value: 30, label: Text('30 days')),
            ],
            selected: {days}, onSelectionChanged: busy ? null : (v) {
              setState(() => days = v.first); load();
            },
          ),
          const SizedBox(height: 16),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.red))
          else if (!busy) ...[
            Row(children: [
              countCard('Taken', taken, Theme.of(context).colorScheme.primary), const SizedBox(width: 8),
              countCard('Skipped', skipped, Colors.red), const SizedBox(width: 8),
              countCard('Unconfirmed', unconfirmed, Colors.orange),
            ]),
            const SizedBox(height: 14),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Confirmed adherence', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              Text(rows.isEmpty ? 'No due doses' : '${(ratio * 100).toStringAsFixed(1)}%',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
              LinearProgressIndicator(value: ratio),
              const SizedBox(height: 8),
              Text('$taken of ${rows.length} recorded scheduled doses.'),
              Text('Unconfirmed does not mean the medicine was missed.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
            ])),
            if (pendingSync > 0) Text('$pendingSync response(s) waiting to sync.',
              style: const TextStyle(color: Colors.orange)),
            const SizedBox(height: 16),
            if (rows.isEmpty) const EmptyPanel(Icons.medication_outlined, 'No scheduled doses are due in this period.'),
            for (final row in rows) Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${row['medicine_name']} • ${row['dose']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Scheduled: ${DateTime.parse(row['scheduled_at'] as String).toLocal()}'),
                Text('Status: ${doseStatus(row, now)}'),
                if (row['recorded_at'] != null)
                  Text('Reported: ${DateTime.parse(row['recorded_at'] as String).toLocal()}'),
                if (widget.editable) Wrap(spacing: 8, children: [
                  OutlinedButton(onPressed: () => record(row,'taken'), child: const Text('Taken')),
                  OutlinedButton(onPressed: () => record(row,'skipped'), child: const Text('Skipped')),
                ]),
              ])),
            ),
          ],
        ],
      )),
    );
  }
}
