import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'medicine_report.dart';
import 'ui.dart';

class DoctorDashboard extends StatefulWidget {
  const DoctorDashboard({super.key, required this.userId});
  final String userId;
  @override State<DoctorDashboard> createState() => _DoctorDashboardState();
}
class _DoctorDashboardState extends State<DoctorDashboard> {
  final db = Supabase.instance.client;
  List<Map<String,dynamic>> patients = [];
  bool busy = true;
  String? error;
  @override void initState() { super.initState(); load(); }

  Future<void> load() async {
    if (!mounted) return;
    setState(() {busy = true; error = null; patients = [];});
    try {
      final links = await db.from('doctor_patients').select('patient_id').eq('doctor_id',widget.userId);
      final result = <Map<String,dynamic>>[];
      for (final link in links) {
        final id = link['patient_id'] as String;
        final p = await db.from('profiles').select('full_name').eq('user_id', id).maybeSingle();
        result.add({'id':id, 'name': p?['full_name'] ?? 'Patient'});
      }
      if (mounted) setState(() => patients = result);
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to load authorised patients.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Doctor dashboard'), actions: [
      IconButton(onPressed: () => openAppearance(context), tooltip: 'Appearance', icon: const Icon(Icons.brightness_6_outlined)),
      IconButton(onPressed: busy ? null : load, icon: const Icon(Icons.refresh)),
      IconButton(onPressed: () async {
        try { await db.auth.signOut(); }
        catch (_) { if (context.mounted) message(context, 'Sign out failed.'); }
      }, icon: const Icon(Icons.logout)),
    ]),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const SectionTitle('My patients', 'Read-only medicine adherence reports'),
      const SizedBox(height: 16),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Your doctor account ID', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8), SelectableText(widget.userId),
        TextButton.icon(onPressed: () async {
          await Clipboard.setData(ClipboardData(text: widget.userId));
          if (context.mounted) message(context, 'Doctor ID copied');
        }, icon: const Icon(Icons.copy), label: const Text('Copy ID')),
        Text('Share this ID with your patient. They must explicitly grant report access.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ])),
      const SizedBox(height: 16),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
      if (!busy && error == null && patients.isEmpty)
        const EmptyPanel(Icons.people_outline, 'No patients have shared reports with you yet.'),
      for (final p in patients) Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
        title: Text(p['name'] as String),
        subtitle: const Text('View medicine report'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) =>
          MedicineReport(patientId: p['id'] as String, patientName: p['name'] as String))),
      )),
    ]),
  );
}

class ShareWithDoctor extends StatefulWidget {
  const ShareWithDoctor({super.key, required this.patientId});
  final String patientId;
  @override State<ShareWithDoctor> createState() => _ShareWithDoctorState();
}
class _ShareWithDoctorState extends State<ShareWithDoctor> {
  final db = Supabase.instance.client;
  final controller = TextEditingController();
  List<Map<String,dynamic>> doctors = [];
  bool busy = false;
  @override void initState() { super.initState(); load(); }
  @override void dispose() { controller.dispose(); super.dispose(); }

  Future<void> load() async {
    try {
      final data = await db.from('doctor_patients').select('doctor_id').eq('patient_id',widget.patientId);
      if (mounted) setState(() => doctors = List<Map<String,dynamic>>.from(data));
    } catch (_) { if (mounted) message(context,'Unable to load sharing settings.'); }
  }

  Future<void> share() async {
    final id = controller.text.trim();
    if (!RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$').hasMatch(id)
        || id == widget.patientId) { message(context,'Enter your doctor account UUID.'); return; }
    final accepted = await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title: const Text('Share medicine history?'),
      content: const Text('This approved doctor will be able to read your name and medicine history, including previous doses. You can revoke access later. Confirm the ID with your doctor first.'),
      actions: [
        TextButton(onPressed:()=>Navigator.pop(c,false), child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true), child:const Text('Share')),
      ]));
    if (accepted != true || !mounted) return;
    setState(() => busy = true);
    try {
      await db.from('doctor_patients').insert({'doctor_id':id,'patient_id':widget.patientId});
      if (mounted) { controller.clear(); message(context,'Report access granted.'); }
      await load();
    } catch (_) {
      if (mounted) message(context,'Cannot share: ID must belong to an approved doctor and not already be linked.');
    } finally { if (mounted) setState(()=>busy=false); }
  }

  Future<void> revoke(String id) async {
    setState(()=>busy=true);
    try {
      await db.from('doctor_patients').delete().eq('doctor_id',id).eq('patient_id',widget.patientId);
      await load();
      if (mounted) message(context,'Access revoked.');
    } catch (_) { if (mounted) message(context,'Could not revoke access.'); }
    finally { if (mounted) setState(()=>busy=false); }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Share with doctor')),
    body: ListView(padding:const EdgeInsets.all(20),children:[
      const SectionTitle('Report sharing','Only doctors you approve can read your medicine history.'),
      const SizedBox(height:16),
      TextField(controller:controller,enabled:!busy,decoration:const InputDecoration(labelText:'Doctor account ID')),
      const SizedBox(height:12),
      FilledButton(onPressed:busy?null:share,child:const Text('Grant report access')),
      const SizedBox(height:20),
      for(final d in doctors) Card(child:ListTile(
        title:Text(d['doctor_id'] as String),
        trailing:TextButton(onPressed:busy?null:()=>revoke(d['doctor_id'] as String),child:const Text('Revoke')),
      )),
    ]),
  );
}
