import 'package:flutter/material.dart';
import 'ui.dart';

// UI only: live values and actions are supplied by the parent later.
class Dashboard extends StatelessWidget {
  final String userName;
  final ValueChanged<int> onOpenTab;
  final Widget? activityCard;
  final Widget? stockWarning, wellnessCard;
  final List<Widget> medicineCards;
  final String medicineSummary;
  final Map<String, String> healthValues;
  final VoidCallback? onAppointments, onMedicineReport;
  final Future<void> Function()? onRefresh;
  final bool loading;
  final String? error;

  const Dashboard({super.key, required this.userName,
    required this.onOpenTab, this.activityCard, this.stockWarning, this.wellnessCard,
    this.medicineCards = const [],
    this.medicineSummary = 'Your daily schedule',
    this.healthValues = const {}, this.onAppointments, this.onMedicineReport,
    this.onRefresh, this.loading = false, this.error});

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        Row(children: [
          const SmartVedaLogo(size: 46),
          const SizedBox(width: 10),
          Text('SmartVeda', style: TextStyle(fontSize: 22,
            fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
          const Spacer(),
          IconButton(onPressed: () => onOpenTab(4),
            icon: Icon(Icons.account_circle_outlined, size: 32, color: Theme.of(context).colorScheme.primary)),
        ]),
        const SizedBox(height: 22),
        Text(longDate(DateTime.now()), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 6),
        Text(greeting(DateTime.now()), style: TextStyle(fontSize: 24, color: Theme.of(context).colorScheme.onSurface)),
        Text(userName, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
        Text('A healthier day starts here.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        if (loading) const LinearProgressIndicator(),
        if (error != null) Panel(child: Text(error!, style: const TextStyle(color: Colors.red))),
        activityCard ?? previewActivity(),
        if (wellnessCard != null) ...[const SizedBox(height: 12), wellnessCard!],
        if (stockWarning != null) ...[const SizedBox(height: 12), stockWarning!],
        const SizedBox(height: 24),
        section(context, 'Medicine reminders', medicineSummary, 1),
        if (onMedicineReport != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: onMedicineReport,
            icon: const Icon(Icons.bar_chart), label: const Text('My medicine report')),
        ],
        const SizedBox(height: 12),
        if (medicineCards.isEmpty)
          const EmptyPanel(Icons.medication_outlined, 'No medicines added yet.')
        else ...medicineCards,
        const SizedBox(height: 24),
        section(context, 'Personal health', 'Your latest recorded values', 3),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: metric(context, 'Heart rate', '-- bpm', Icons.favorite_outline, Colors.pink)),
          const SizedBox(width: 12),
          Expanded(child: metric(context, 'Weight', '-- kg', Icons.monitor_weight_outlined, Colors.indigo)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: metric(context, 'Blood pressure', '-- mmHg', Icons.monitor_heart_outlined, Colors.orange)),
          const SizedBox(width: 12),
          Expanded(child: metric(context, 'Water intake', '-- L', Icons.water_drop_outlined, Colors.blue)),
        ]),
        if (onAppointments != null) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: onAppointments,
            icon: const Icon(Icons.calendar_month), label: const Text('Doctor appointments')),
        ],
      ],
    );
    if (onRefresh == null) return content;
    return RefreshIndicator(onRefresh: onRefresh!, child: content);
  }

  Widget section(BuildContext context, String title, String subtitle, int tab) {
    return Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
        Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
      ])),
      TextButton(onPressed: () => onOpenTab(tab), child: const Text('View all')),
    ]);
  }

  Widget previewActivity() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF0E5644), Color(0xFF1D9272)]),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('DAILY ACTIVITY', style: TextStyle(color: Colors.white70, letterSpacing: 1.4)),
        const SizedBox(height: 14),
        const Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('--', style: TextStyle(color: Colors.white, fontSize: 46, fontWeight: FontWeight.bold)),
            Text('Steps today', style: TextStyle(color: Colors.white)),
            Text('Goal: 10000 steps', style: TextStyle(color: Colors.white70)),
          ])),
          SizedBox(width: 90, height: 90, child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(child: CircularProgressIndicator(value: 0, strokeWidth: 9,
              color: Color(0xFFB6F2DA), backgroundColor: Colors.white24)),
            Icon(Icons.directions_walk, color: Color(0xFFB6F2DA), size: 40),
          ])),
        ]),
        const SizedBox(height: 14),
        const Text('Step sensor not connected', style: TextStyle(color: Colors.white70)),
        TextButton(onPressed: () => onOpenTab(2),
          child: const Text('View activity', style: TextStyle(color: Colors.white))),
      ]),
    );
  }

  Widget metric(BuildContext context, String kind, String fallback, IconData icon, Color color) {
    return InkWell(onTap: () => onOpenTab(3), borderRadius: BorderRadius.circular(22),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(backgroundColor: color.withAlpha(25), child: Icon(icon, color: color)),
        const SizedBox(height: 12),
        Text(kind, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
        Text(healthValues[kind] ?? fallback, style: TextStyle(color: Theme.of(context).colorScheme.onSurface,
          fontSize: 18, fontWeight: FontWeight.bold)),
      ])));
  }
}
