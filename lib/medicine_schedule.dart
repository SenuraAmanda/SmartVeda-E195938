import 'package:flutter/material.dart';
import 'ui.dart';

List<String> customDays(Map<String, dynamic> m) =>
    List<String>.from(m['custom_days'] as List? ?? []);
List<int> weeklyDays(Map<String, dynamic> m) =>
    List<int>.from(m['weekly_days'] as List? ?? []);
// Times are stored as minutes after midnight, independently of repeat dates.
// Existing medicines fall back to their original hour/minute.
List<int> doseTimes(Map<String,dynamic> m) {
  final raw = m['dose_times'];
  final times = <int>{};
  if (raw is List) {
    for (final value in raw) {
      if (value is int && value >= 0 && value < 1440) times.add(value);
    }
  }
  if (times.isEmpty && m['hour'] is int && m['minute'] is int) {
    final value = (m['hour'] as int) * 60 + (m['minute'] as int);
    if (value >= 0 && value < 1440) times.add(value);
  }
  return times.toList()..sort();
}

String doseTimeLabel(BuildContext context, int minuteOfDay) =>
    TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60).format(context);

bool scheduledOn(Map<String, dynamic> m, DateTime date) {
  final start = m['schedule_start'] as String?;
  if (start != null && dayKey(date).compareTo(start) < 0) return false;
  switch (m['frequency']) {
    case 'weekly': return weeklyDays(m).contains(date.weekday);
    case 'monthly': return date.day == (m['monthly_day'] ?? 1);
    case 'custom': return customDays(m).contains(dayKey(date));
    default: return true;
  }
}

List<DateTime> nextAlarms(Map<String,dynamic> m, DateTime now) {
  final frequency = m['frequency'] ?? 'daily';
  final dates = <DateTime>[];
  if (frequency == 'custom') {
    for (final day in customDays(m)) {
      final date = DateTime.tryParse(day);
      if (date != null) dates.add(date);
    }
  } else {
    final horizon = frequency == 'monthly' ? 93 : frequency == 'weekly' ? 35 : 14;
    for (int i=0;i<horizon;i++) {
      dates.add(DateTime(now.year,now.month,now.day+i));
    }
  }
  final result = <DateTime>[];
  for (final date in dates) {
    if (!scheduledOn(m,date)) continue;
    for (final minutes in doseTimes(m)) {
      final when = DateTime(date.year,date.month,date.day,minutes ~/ 60,minutes % 60);
      if (when.isAfter(now)) result.add(when);
    }
  }
  result.sort();
  return result;
}
String frequencyLabel(Map<String,dynamic> m) {
  const weekdays = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
  switch(m['frequency']) {
    case 'weekly': return 'Weekly: ${weeklyDays(m).where((d)=>d>=1&&d<=7).map((d)=>weekdays[d-1]).join(', ')}';
    case 'monthly': return 'Monthly: day ${m['monthly_day']}';
    case 'custom': return 'Custom: ${customDays(m).length} selected dates';
    default: return 'Daily';
  }
}

Future<List<String>?> pickCustomDays(BuildContext context,List<String> initial) =>
  showDialog<List<String>>(context:context,builder:(_)=>CustomDaysDialog(initial:initial));

class CustomDaysDialog extends StatefulWidget {
  const CustomDaysDialog({super.key,required this.initial});
  final List<String> initial;
  @override State<CustomDaysDialog> createState()=>_CustomDaysDialogState();
}
class _CustomDaysDialogState extends State<CustomDaysDialog> {
  final now=DateTime.now();
  late DateTime month=DateTime(now.year,now.month);
  late Set<String> selected=widget.initial.where((d)=>d.compareTo(dayKey(now))>=0).toSet();
  static const months=['January','February','March','April','May','June','July','August','September','October','November','December'];
  @override Widget build(BuildContext context) {
    final first=DateTime(month.year,month.month);
    final last=DateTime(month.year,month.month+1,0).day;
    final offset=first.weekday-1;
    final today=dayKey(now);
    final limit=dayKey(DateTime(now.year,now.month,now.day+365));
    return AlertDialog(
      title:const Text('Choose reminder dates'),
      content:SizedBox(width:340,child:SingleChildScrollView(child:Column(
        mainAxisSize:MainAxisSize.min,children:[
        Row(children:[
          IconButton(onPressed:month.isAfter(DateTime(now.year,now.month))?()=>setState(()=>month=DateTime(month.year,month.month-1)):null,icon:const Icon(Icons.chevron_left)),
          Expanded(child:Text('${months[month.month-1]} ${month.year}',textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.bold))),
          IconButton(onPressed:dayKey(DateTime(month.year,month.month+1)).compareTo(limit)<=0?()=>setState(()=>month=DateTime(month.year,month.month+1)):null,icon:const Icon(Icons.chevron_right)),
        ]),
        GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:7,children:[
          for(final label in ['M','T','W','T','F','S','S']) Center(child:Text(label,style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          for(int i=0;i<offset;i++) const SizedBox(),
          for(int d=1;d<=last;d++) dateCell(DateTime(month.year,month.month,d),today,limit),
        ]),
        const SizedBox(height:12),
        Text('${selected.where((d)=>d.compareTo(today)>=0).length} dates selected (max 60)'),
        TextButton(onPressed:()=>setState(()=>selected.clear()),child:const Text('Clear all')),
      ]))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
        FilledButton(onPressed:(){
          final list=selected.where((d)=>d.compareTo(today)>=0&&d.compareTo(limit)<=0).toList()..sort();
          if(list.isEmpty){message(context,'Select at least one future date.');return;}
          Navigator.pop(context,list);
        },child:const Text('OK')),
      ],
    );
  }
  Widget dateCell(DateTime date,String today,String limit){
    final key=dayKey(date);
    final enabled=key.compareTo(today)>=0&&key.compareTo(limit)<=0;
    final active=selected.contains(key);
    return Padding(padding:const EdgeInsets.all(2),child:Material(
      color:active?green:Colors.transparent,shape:const CircleBorder(),
      child:InkWell(customBorder:const CircleBorder(),onTap:!enabled?null:()=>setState((){
        if(active){selected.remove(key);}else if(selected.length<60){selected.add(key);}
        else{message(context,'Choose up to 60 dates.');}
      }),child:Center(child:Text('${date.day}',style:TextStyle(color:active?Colors.white:enabled?Theme.of(context).colorScheme.onSurface:Colors.grey,fontWeight:active?FontWeight.bold:FontWeight.normal)))),
    ));
  }
}
