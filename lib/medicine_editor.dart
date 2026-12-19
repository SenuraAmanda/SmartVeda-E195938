import 'package:flutter/material.dart';
import 'ui.dart';
import 'medicine_schedule.dart';

class MedicineEditor extends StatefulWidget {
  const MedicineEditor({super.key,this.medicine});
  final Map<String,dynamic>? medicine;
  @override State<MedicineEditor> createState()=>_MedicineEditorState();
}
class _MedicineEditorState extends State<MedicineEditor>{
  late final m=widget.medicine??<String,dynamic>{};
  late final condition=TextEditingController(text:m['condition_name'] as String? ?? '');
  late final name=TextEditingController(text:m['name'] as String? ?? '');
  late final dose=TextEditingController(text:m['dose'] as String? ?? '');
  late final stock=TextEditingController(text:m['stock_quantity']?.toString()??'');
  late final units=TextEditingController(text:(m['units_per_dose']??1).toString());
  late final threshold=TextEditingController(text:(m['low_stock_threshold']??5).toString());
  late String frequency=m['frequency'] as String? ?? 'daily';
  late Set<int> weekdays=weeklyDays(m).toSet();
  late List<String> dates=customDays(m);
  late int monthlyDay=(m['monthly_day'] as int?)??DateTime.now().day;
  late Set<int> times=doseTimes(m).toSet();
  static const presets=<int,String>{480:'Morning',780:'Afternoon',1200:'Night'};
  static const maxTimes=6;

  void toggleTime(int minutes, bool selected) {
    if (selected && times.length>=maxTimes && !times.contains(minutes)) {
      message(context,'Choose up to six dose times.');
      return;
    }
    setState(() {
      if (selected) { times.add(minutes); } else { times.remove(minutes); }
    });
  }

  Future<void> customTime([int? previous]) async {
    final selected=await showTimePicker(
      context:context,
      initialTime:previous==null?TimeOfDay.now():TimeOfDay(hour:previous~/60,minute:previous%60),
    );
    if (selected==null||!mounted) return;
    final minutes=selected.hour*60+selected.minute;
    if (minutes!=previous && times.contains(minutes)) {
      message(context,'This time is already selected.');
      return;
    }
    if (previous==null && times.length>=maxTimes) {
      message(context,'Choose up to six dose times.');
      return;
    }
    setState(() {
      if(previous!=null) times.remove(previous);
      times.add(minutes);
    });
  }

  Widget timeSelector() {
    final ordered=times.toList()..sort();
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const SectionTitle('Dose times','Select one or more times on each scheduled day'),
      const SizedBox(height:8),
      Text('Choose times from your prescribed schedule. Presets are editable examples.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height:8),
      Wrap(spacing:8,runSpacing:4,children:[
        for(final entry in presets.entries)
          FilterChip(
            avatar:Icon(entry.key==480?Icons.wb_sunny_outlined:entry.key==780?Icons.light_mode_outlined:Icons.nightlight_round),
            label:Text('${entry.value} • ${doseTimeLabel(context,entry.key)}'),
            selected:times.contains(entry.key),
            onSelected:(selected)=>toggleTime(entry.key,selected),
          ),
      ]),
      const SizedBox(height:8),
      OutlinedButton.icon(
        onPressed:times.length>=maxTimes?null:()=>customTime(),
        icon:const Icon(Icons.add_alarm),
        label:const Text('Add custom time'),
      ),
      for(final minutes in ordered)
        ListTile(
          contentPadding:EdgeInsets.zero,
          leading:const Icon(Icons.schedule,color:green),
          title:Text(doseTimeLabel(context,minutes)),
          subtitle:Text(presets[minutes]??'Custom time'),
          trailing:Row(mainAxisSize:MainAxisSize.min,children:[
            IconButton(tooltip:'Edit time',onPressed:()=>customTime(minutes),icon:const Icon(Icons.edit_outlined)),
            IconButton(tooltip:'Remove time',onPressed:()=>toggleTime(minutes,false),icon:const Icon(Icons.close)),
          ]),
        ),
      Text('${ordered.length} dose time(s) selected',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ]);
  }
  final form=GlobalKey<FormState>();
  @override void dispose(){for(final c in [condition,name,dose,stock,units,threshold]){c.dispose();}super.dispose();}
  String? requiredField(String? s)=>s==null||s.trim().isEmpty?'Required':null;
  String? integer(String? s,{bool positive=false}){
    final v=int.tryParse(s?.trim()??'');
    if(v==null||v<(positive?1:0)||v>1000000)return positive?'Enter 1–1000000':'Enter 0–1000000';
    return null;
  }
  Widget field(TextEditingController c,String label,{String? hint,bool number=false,String? Function(String?)? validate}){
    return Padding(padding:const EdgeInsets.only(bottom:14),child:TextFormField(controller:c,
      maxLength:number?null:100,keyboardType:number?TextInputType.number:TextInputType.text,
      decoration:InputDecoration(labelText:label,hintText:hint),validator:validate??requiredField));
  }
  void save(){
    if(!form.currentState!.validate())return;
    if(times.isEmpty){message(context,'Select at least one dose time.');return;}
    final ordered=times.toList()..sort();
    if(frequency=='weekly'&&weekdays.isEmpty){message(context,'Choose at least one weekday.');return;}
    final today=dayKey(DateTime.now());
    final futureDates=dates.where((d)=>d.compareTo(today)>=0).toList()..sort();
    if(frequency=='custom'&&futureDates.isEmpty){message(context,'Choose at least one reminder date.');return;}
    Navigator.pop(context,<String,dynamic>{
      'condition_name':condition.text.trim(),'name':name.text.trim(),'dose':dose.text.trim(),
      'frequency':frequency,'weekly_days':weekdays.toList()..sort(),'monthly_day':monthlyDay,
      'custom_days':futureDates,'dose_times':ordered,
      'hour':ordered.first~/60,'minute':ordered.first%60,
      'stock_quantity':stock.text.trim().isEmpty?null:int.parse(stock.text.trim()),
      'units_per_dose':int.parse(units.text.trim()),'low_stock_threshold':int.parse(threshold.text.trim()),
      'schedule_start':m['schedule_start']??today,
    });
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text(m.isEmpty?'Add medicine':'Edit medicine')),
    body:SafeArea(child:Form(key:form,child:ListView(padding:const EdgeInsets.all(20),children:[
      const SectionTitle('Medicine details','Enter the condition and prescribed medicine'),
      const SizedBox(height:16),
      field(condition,'Illness / condition',hint:'e.g. Allergy'),
      field(name,'Medicine name'),
      field(dose,'Prescribed dose',hint:'e.g. 1 tablet'),
      const SectionTitle('Alarm schedule','Choose how often the alarm rings'),
      const SizedBox(height:12),
      DropdownButtonFormField<String>(initialValue:frequency,decoration:const InputDecoration(labelText:'Repeat'),
        items:const [DropdownMenuItem(value:'daily',child:Text('Daily')),DropdownMenuItem(value:'weekly',child:Text('Weekly')),DropdownMenuItem(value:'monthly',child:Text('Monthly')),DropdownMenuItem(value:'custom',child:Text('Custom dates'))],
        onChanged:(v){if(v!=null)setState(()=>frequency=v);}),
      if(frequency=='weekly')...[
        const SizedBox(height:12),
        Wrap(spacing:6,children:[for(int i=1;i<=7;i++) FilterChip(label:Text(['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][i-1]),selected:weekdays.contains(i),onSelected:(v)=>setState((){if(v){weekdays.add(i);}else{weekdays.remove(i);}}))]),
      ],
      if(frequency=='monthly')...[
        const SizedBox(height:12),
        DropdownButtonFormField<int>(initialValue:monthlyDay,decoration:const InputDecoration(labelText:'Day of month'),
          items:[for(int i=1;i<=31;i++) DropdownMenuItem(value:i,child:Text('$i'))],onChanged:(v){if(v!=null)setState(()=>monthlyDay=v);}),
        Text('Months without this day are skipped.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
      if(frequency=='custom')...[
        const SizedBox(height:12),
        OutlinedButton.icon(onPressed:()async{final chosen=await pickCustomDays(context,dates);if(chosen!=null&&mounted)setState(()=>dates=chosen);},icon:const Icon(Icons.calendar_month),label:const Text('Select dates on calendar')),
        Wrap(spacing:6,children:[for(final day in dates) Chip(label:Text(day),onDeleted:()=>setState(()=>dates.remove(day)))]),
      ],
      const SizedBox(height:12),
      timeSelector(),
      const SizedBox(height:20),
      const SectionTitle('Medicine stock','Track tablets or other countable units'),
      const SizedBox(height:12),
      field(stock,'Current stock (units)',number:true,hint:'Leave blank to disable tracking',validate:(s)=>s==null||s.trim().isEmpty?null:integer(s.trim())),
      field(units,'Units used per dose',number:true,validate:(s)=>integer(s,positive:true)),
      field(threshold,'Low stock warning at (units)',number:true,validate:integer),
      Text('Stock changes when you confirm Taken. This is inventory tracking, not advice about your dose.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height:20),
      FilledButton.icon(onPressed:save,icon:const Icon(Icons.save),label:const Text('Save medicine')),
    ]))),
  );
}
