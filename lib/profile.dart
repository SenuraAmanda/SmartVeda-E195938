import 'package:flutter/material.dart';
import 'ui.dart';

class ProfilePage extends StatelessWidget {
  final String userName;
  final String email;
  final int stepGoal;
  final void Function(String, int) onSave;
  final VoidCallback? onAppointments, onActivity, onSignOut, onMedicineReport;
  final bool saving;
  final Map<String,dynamic> health;
  final VoidCallback? onHealthEdit;

  const ProfilePage({super.key, required this.userName, required this.onSave,
    this.email = '', this.stepGoal = 10000, this.onAppointments,
    this.onActivity, this.onSignOut, this.onMedicineReport, this.saving = false,
    this.health = const {}, this.onHealthEdit});

  Future<void> edit(BuildContext context) async {
    final name = TextEditingController(text: userName);
    final goal = TextEditingController(text: stepGoal.toString());
    final result = await showDialog<Map<String, dynamic>>(context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit profile'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 100,
            decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 12),
          TextField(controller: goal, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Daily step goal')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            final target = int.tryParse(goal.text);
            if (name.text.trim().isEmpty || target == null || target < 100 || target > 100000) {
              message(dialogContext, 'Enter a name and goal from 100 to 100000.');
              return;
            }
            Navigator.pop(dialogContext, {'name': name.text.trim(), 'goal': target});
          }, child: const Text('Save')),
        ],
      ),
    );
    // Wait until the closing dialog no longer uses its controllers.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    name.dispose(); goal.dispose();
    if (result != null && context.mounted) onSave(result['name'] as String, result['goal'] as int);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SectionTitle('My profile', 'Account and preferences'),
      const SizedBox(height: 22),
      Panel(child: Column(children: [
        const CircleAvatar(radius: 48, backgroundColor: Color(0xFFD8EFE4),
          child: Icon(Icons.person_outline, color: green, size: 48)),
        const SizedBox(height: 14),
        Text(userName, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
        if (email.isNotEmpty) Text(email, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        Text('Daily goal: $stepGoal steps', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 14),
        OutlinedButton.icon(onPressed: saving ? null : () => edit(context),
          icon: const Icon(Icons.edit_outlined), label: const Text('Edit name & step goal')),
      ])),
      const SizedBox(height: 16),
      if (onHealthEdit != null) ...[
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
          const Text('Personal health details',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
          ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.height),title:const Text('Height'),trailing:Text(health['height_cm']==null?'Not set':"${health['height_cm']} cm")),
          ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.monitor_weight_outlined),title:const Text('Weight'),trailing:Text(health['weight_kg']==null?'Not set':"${health['weight_kg']} kg")),
          ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.bloodtype_outlined),title:const Text('Blood group'),trailing:Text(health['blood_group']?.toString()??'Unknown')),
          ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.water_drop_outlined),title:const Text('Water goal'),trailing:Text(health['water_goal_ml']==null?'Not set':"${health['water_goal_ml']} mL")),
          OutlinedButton.icon(onPressed:saving?null:onHealthEdit,icon:const Icon(Icons.edit_outlined),label:const Text('Edit health details')),
        ])),
        const SizedBox(height:16),
      ],
      const ThemeSettings(),
      const SizedBox(height: 16),
      if (onAppointments != null || onActivity != null || onSignOut != null || onMedicineReport != null)
        Panel(child: Column(children: [
          if (onMedicineReport != null) ListTile(leading: const Icon(Icons.medication_outlined),
            title: const Text('My medicine report'), onTap: onMedicineReport),
          if (onAppointments != null) ListTile(leading: const Icon(Icons.calendar_month),
            title: const Text('Appointments'), onTap: onAppointments),
          if (onActivity != null) ListTile(leading: const Icon(Icons.bar_chart),
            title: const Text('Activity history'), onTap: onActivity),
          if (onSignOut != null) ListTile(leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Sign out'), onTap: saving ? null : onSignOut),
        ])),
      const SizedBox(height: 24),
      Center(child: Text('SmartVeda • 1.0', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
    ]);
  }
}
