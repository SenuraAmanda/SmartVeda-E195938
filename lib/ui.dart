import 'package:flutter/material.dart';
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

ThemeData appTheme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: green),
  scaffoldBackgroundColor: paper,
  inputDecorationTheme: InputDecorationTheme(
    filled: true, fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16),borderSide: const BorderSide(color: Color(0xFFDCE8E2))),
  ),
  filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
    backgroundColor: green, foregroundColor: Colors.white,
    minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  )),
  navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: Color(0xFFD8EFE4)),
);
void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  @override Widget build(BuildContext context) => Container(
    width: double.infinity, padding: padding,
    decoration: BoxDecoration(color: Colors.white,borderRadius: BorderRadius.circular(22),border: Border.all(color: const Color(0xFFE1EBE6))),
    child: child,
  );
}
class SectionTitle extends StatelessWidget {
  final String title, subtitle;
  const SectionTitle(this.title, this.subtitle, {super.key});
  @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start,children:[
    Text(title,style: const TextStyle(fontSize:28,fontWeight:FontWeight.w800,color:ink)),
    const SizedBox(height:4),Text(subtitle,style: const TextStyle(color:muted)),
  ]);
}
class EmptyPanel extends StatelessWidget {
  final IconData icon; final String text;
  const EmptyPanel(this.icon,this.text,{super.key});
  @override Widget build(BuildContext context) => Panel(child: Column(children:[Icon(icon,color:green,size:36),const SizedBox(height:10),Text(text,textAlign:TextAlign.center,style:const TextStyle(color:muted))]));
}
