import 'package:flutter/material.dart';
import 'ui.dart';

class HealthProfilePage extends StatefulWidget {
  const HealthProfilePage({super.key,required this.values});
  final Map<String,dynamic> values;
  @override State<HealthProfilePage> createState()=>_HealthProfilePageState();
}
class _HealthProfilePageState extends State<HealthProfilePage>{
  late final height=TextEditingController(text:widget.values['height_cm']?.toString()??'');
  late final weight=TextEditingController(text:widget.values['weight_kg']?.toString()??'');
  late final goal=TextEditingController(text:widget.values['water_goal_ml']?.toString()??'');
  late String group=widget.values['blood_group'] as String? ?? 'Unknown';
  final form=GlobalKey<FormState>();
  @override void dispose(){height.dispose();weight.dispose();goal.dispose();super.dispose();}
  String? number(String? input,num min,num max,{bool integer=false}){
    final text=input?.trim()??'';
    if(text.isEmpty)return null;
    final n=integer?int.tryParse(text):double.tryParse(text);
    if(n==null||!n.isFinite||n<min||n>max)return 'Enter a value between $min and $max';
    return null;
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Personal health profile')),
    body:Form(key:form,child:ListView(padding:const EdgeInsets.all(20),children:[
      const SectionTitle('Your measurements','Optional, self-reported information'),
      const SizedBox(height:16),
      TextFormField(controller:height,keyboardType:const TextInputType.numberWithOptions(decimal:true),
        decoration:const InputDecoration(labelText:'Height (cm)'),validator:(v)=>number(v,30,300)),
      const SizedBox(height:14),
      TextFormField(controller:weight,keyboardType:const TextInputType.numberWithOptions(decimal:true),
        decoration:const InputDecoration(labelText:'Weight (kg)'),validator:(v)=>number(v,2,500)),
      const SizedBox(height:14),
      DropdownButtonFormField<String>(initialValue:group,decoration:const InputDecoration(labelText:'Blood group'),
        items:['Unknown','A+','A-','B+','B-','AB+','AB-','O+','O-'].map((g)=>DropdownMenuItem(value:g,child:Text(g))).toList(),
        onChanged:(v){if(v!=null)setState(()=>group=v);}),
      const SizedBox(height:14),
      TextFormField(controller:goal,keyboardType:TextInputType.number,
        decoration:const InputDecoration(labelText:'Daily water goal (mL)',hintText:'Your chosen goal'),
        validator:(v)=>number(v,100,10000,integer:true)),
      const SizedBox(height:12),
      Text('Choose a water goal appropriate to you. Follow any fluid limits recommended by your clinician. Steps alone cannot determine hydration needs.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height:20),
      FilledButton.icon(onPressed:(){
        if(!form.currentState!.validate())return;
        Navigator.pop(context,<String,dynamic>{
          'height_cm':double.tryParse(height.text.trim()),
          'weight_kg':double.tryParse(weight.text.trim()),
          'blood_group':group=='Unknown'?null:group,
          'water_goal_ml':int.tryParse(goal.text.trim()),
        });
      },icon:const Icon(Icons.save),label:const Text('Save health profile')),
    ])),
  );
}

double? estimatedDistanceKm(int? steps,num? heightCm) {
  if(steps==null||heightCm==null||heightCm<=0)return null;
  return steps*heightCm*0.415/100000;
}
double? estimatedWalkingCalories(int? steps,num? heightCm,num? weightKg){
  final km=estimatedDistanceKm(steps,heightCm);
  if(km==null||weightKg==null||weightKg<=0)return null;
  return km*weightKg*0.5;
}
