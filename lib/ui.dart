import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
const green = Color(0xFF15735D);
const ink = Color(0xFF18372F);
const muted = Color(0xFF667D74);
const paper = Color(0xFFF3F7F5);

String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';
String greeting(DateTime now) {
  if (now.hour < 12) return 'Good morning,';
  if (now.hour < 17) return 'Good afternoon,';
  return 'Good evening,';
}
String longDate(DateTime d) {
  const days = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return '${days[d.weekday-1]}, ${d.day} ${months[d.month-1]}';
}
String timeLabel(int h, int m) => '${h%12 == 0 ? 12 : h%12}:${m.toString().padLeft(2,'0')} ${h < 12 ? 'AM' : 'PM'}';

// Theme is a local device preference, shared across patient and doctor views.
final appThemeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

Future<void> restoreTheme() async {
  final preferences = await SharedPreferences.getInstance();
  final saved = preferences.getString('smartveda.theme');
  appThemeMode.value = saved == 'dark' ? ThemeMode.dark :
      saved == 'light' ? ThemeMode.light : ThemeMode.system;
}

Future<void> changeTheme(ThemeMode mode) async {
  appThemeMode.value = mode;
  final preferences = await SharedPreferences.getInstance();
  await preferences.setString('smartveda.theme', mode.name);
}

class ThemeSettings extends StatelessWidget {
  const ThemeSettings({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appThemeMode,
    builder: (context, mode, _) => Panel(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Appearance', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final option in ThemeMode.values)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(option == ThemeMode.dark ? Icons.dark_mode_outlined :
                option == ThemeMode.light ? Icons.light_mode_outlined : Icons.settings_brightness),
            title: Text(option == ThemeMode.dark ? 'Dark' :
                option == ThemeMode.light ? 'Light' : 'Follow phone settings'),
            trailing: Icon(mode == option ? Icons.radio_button_checked : Icons.radio_button_unchecked),
            onTap: () async {
              try {
                await changeTheme(option);
              } catch (_) {
                if (context.mounted) message(context, 'Could not save appearance preference.');
              }
            },
          ),
      ],
    )),
  );
}

void openAppearance(BuildContext context) {
  showModalBottomSheet<void>(context: context, showDragHandle: true,
    builder: (_) => const SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.all(20), child: ThemeSettings())));
}

class SmartVedaLogo extends StatelessWidget {
  final double size;
  const SmartVedaLogo({super.key, this.size = 48});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .23),
    child: Image.asset('assets/smartveda_logo.png', width: size, height: size,
      fit: BoxFit.cover),
  );
}

ThemeData appTheme({Brightness brightness = Brightness.light}) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: green, brightness: brightness);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF101C18) : paper,
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: dark ? const Color(0xFF24372F) : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      backgroundColor: dark ? const Color(0xFF80D7B8) : green,
      foregroundColor: dark ? const Color(0xFF103B2D) : Colors.white,
      minimumSize: const Size(0, 50),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    )),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF192B24) : Colors.white,
      indicatorColor: dark ? const Color(0xFF305B4B) : const Color(0xFFD8EFE4)),
  );
}
void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  @override Widget build(BuildContext context) => Container(
    width: double.infinity, padding: padding,
    decoration: BoxDecoration(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF192B24) : Colors.white,borderRadius: BorderRadius.circular(22),border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
    child: child,
  );
}
class SectionTitle extends StatelessWidget {
  final String title, subtitle;
  const SectionTitle(this.title, this.subtitle, {super.key});
  @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
    Text(title,style: TextStyle(fontSize:28,fontWeight:FontWeight.w800,color:Theme.of(context).colorScheme.onSurface)),
    const SizedBox(height:4),Text(subtitle,style: TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant)),
  ]);
}
class EmptyPanel extends StatelessWidget {
  final IconData icon; final String text;
  const EmptyPanel(this.icon,this.text,{super.key});
  @override Widget build(BuildContext context) => Panel(child: Column(children:[Icon(icon,color:Theme.of(context).colorScheme.primary,size:36),const SizedBox(height:10),Text(text,textAlign:TextAlign.center,style:const TextStyle(color:muted))]));
}
