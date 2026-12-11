import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alarm/alarm.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'notifications.dart';
import 'steps.dart';
import 'ui.dart';
import 'dashboard.dart';
import 'profile.dart';
import 'medicine_report.dart';
import 'doctor_dashboard.dart';

typedef RowData = Map<String,dynamic>;
class HomePage extends StatefulWidget {
  final User user;
  const HomePage({super.key,required this.user});
  @override State<HomePage> createState()=>_HomePageState();
}
class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final db=Supabase.instance.client;
  late final StepTracker tracker;
  late String name;
  int goal=10000, tab=0;
  bool loading=true, saving=false, doctor=false, ringShowing=false, refreshingAlarms=false;
  int pendingSync=0;
  StreamSubscription<AlarmSet>? alarmSubscription;
  final Set<int> presentedAlarms={};
  String? error;
  List<RowData> medicines=[], logs=[], vitals=[], stepHistory=[];
  Timer? clock;
  String day=dayKey(DateTime.now());
  String get uid=>widget.user.id;
  @override void initState(){
    super.initState();
    name=(widget.user.userMetadata?['full_name'] as String?)??'Member';
    tracker=StepTracker(uid)..addListener(onSteps);
    WidgetsBinding.instance.addObserver(this);
    clock=Timer.periodic(const Duration(seconds:30),(_){if(!mounted)return;final today=dayKey(DateTime.now());if(day!=today){day=today;load();}else{setState((){});}});
    load();
    startAlarmListener();
  }

  Future<void> startAlarmListener() async {
    try {
      await Reminders.init();
      if (!mounted) return;
      alarmSubscription=Alarm.ringing.listen((set) {
        for (final a in set.alarms) { if (!ringShowing) showRing(a); }
      });
      await checkRinging();
    } catch (_) {
      if (mounted) message(context,'Alarm service is unavailable.');
    }
  }

  Future<void> checkRinging() async {
    if (!Reminders.ready || ringShowing || !mounted) return;
    try {
      for (final a in await Alarm.getAlarms()) {
        if (await Alarm.isRinging(a.id) && !ringShowing && mounted) {
          await showRing(a);
        }
      }
    } catch (_) { /* native service unavailable */ }
  }

  Future<void> showRing(AlarmSettings alarm) async {
    final row=Reminders.payload(alarm);
    if (row==null || row['user_id']!=uid || !mounted || ringShowing ||
        presentedAlarms.contains(alarm.id)) return;
    ringShowing=true;
    presentedAlarms.add(alarm.id);
    try {
      final choice=await showDialog<String>(context:context,barrierDismissible:false,
        builder:(c)=>PopScope(canPop:false,child:Dialog.fullscreen(
          child:Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(
            padding:const EdgeInsets.all(28),
            child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
              const CircleAvatar(radius:58,backgroundColor:Color(0xFFD8EFE4),
                child:Icon(Icons.alarm,size:60,color:green)),
              const SizedBox(height:24),
              const Text('Medicine alarm',style:TextStyle(fontSize:30,fontWeight:FontWeight.bold,color:ink)),
              const SizedBox(height:18),
              Text('${row['medicine_name']}',textAlign:TextAlign.center,
                style:const TextStyle(fontSize:25,fontWeight:FontWeight.bold)),
              Text('${row['dose']}',style:const TextStyle(fontSize:18,color:muted)),
              const SizedBox(height:18),
              const Text('Have you taken your prescribed dose?',textAlign:TextAlign.center),
              const SizedBox(height:24),
              SizedBox(width:double.infinity,child:FilledButton.icon(
                onPressed:()=>Navigator.pop(c,'taken'),icon:const Icon(Icons.check),label:const Text('Taken'))),
              const SizedBox(height:10),
              SizedBox(width:double.infinity,child:OutlinedButton.icon(
                onPressed:()=>Navigator.pop(c,'skipped'),icon:const Icon(Icons.close),label:const Text('Skipped'))),
              const SizedBox(height:10),
              SizedBox(width:double.infinity,child:OutlinedButton.icon(
                onPressed:()=>Navigator.pop(c,'snooze'),icon:const Icon(Icons.snooze),label:const Text('Snooze 10 minutes'))),
              TextButton(onPressed:()=>Navigator.pop(c,'stop'),child:const Text('Stop sound without confirming')),
            ]),
          )))),
        )));
      if (choice=='snooze') {
        await Alarm.stop(alarm.id);
        await Reminders.ringAt(row,DateTime.now().add(const Duration(minutes:10)));
      } else if (choice=='taken' || choice=='skipped') {
        await Reminders.record(uid,alarm.id,choice!);
        if (mounted) message(context,'Dose response saved locally.');
        await load();
      } else if (choice=='stop') {
        await Alarm.stop(alarm.id);
      }
    } catch (_) {
      if (mounted) message(context,'Alarm action could not be completed. Open the medicine report to confirm.');
    } finally {
      ringShowing=false;
      presentedAlarms.remove(alarm.id);
      if (mounted) { unawaited(checkRinging()); }
    }
  }

  void onSteps(){if(mounted)setState((){});}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed&&mounted){setState((){});unawaited(checkRinging());unawaited(load());}}
  @override void dispose(){clock?.cancel();alarmSubscription?.cancel();WidgetsBinding.instance.removeObserver(this);tracker.removeListener(onSteps);tracker.dispose();super.dispose();}
  Future<void> load() async {
    if(!mounted)return;
    setState((){loading=true;error=null;});
    try{
      pendingSync=await Reminders.flush(uid);
      final role=await db.from('approved_doctors').select('user_id').eq('user_id',uid).maybeSingle();
      if (!mounted) return;
      if (role!=null) {
        setState(()=>doctor=true);
        return;
      }
      if (doctor) setState(()=>doctor=false);
      final profile=await db.from('profiles').select().eq('user_id',uid).maybeSingle();
      if(profile==null){await db.from('profiles').insert({'user_id':uid,'full_name':name,'step_goal':goal});}
      final m=await db.from('medicines').select().eq('user_id',uid).order('hour').order('minute');
      final l=await db.from('medicine_doses').select().eq('user_id',uid).eq('day',dayKey(DateTime.now()));
      final v=await db.from('vitals').select().eq('user_id',uid).order('created_at',ascending:false).limit(100);
      final s=await db.from('daily_steps').select().eq('user_id',uid).order('day',ascending:false).limit(30);
      if(!mounted)return;
      setState((){if(profile!=null){name=profile['full_name'] as String;goal=profile['step_goal'] as int;}medicines=List<RowData>.from(m);logs=List<RowData>.from(l);vitals=List<RowData>.from(v);stepHistory=List<RowData>.from(s);});
      if (mounted && await Reminders.enabled(uid) && !refreshingAlarms && !saving) { unawaited(refreshAlarms().then<void>((_) {})); }
    }catch(_){if(mounted)setState(()=>error='Unable to load your records. Check the database setup and connection.');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> action(Future<void> Function() work,{String success='Saved'}) async {
    if(saving || refreshingAlarms) { if(mounted) message(context,'Alarm refresh is in progress. Try again shortly.'); return; }
    setState(()=>saving=true);
    try{await work();if(mounted){message(context,success);await load();}}
    catch(_){if(mounted)message(context,'Could not complete this action. Check your connection and try again.');}
    finally{if(mounted)setState(()=>saving=false);}
  }
  RowData? doseFor(RowData m) {
    for (final l in logs) { if (l['medicine_id']==m['id']) return l; }
    return null;
  }
  Future<bool> refreshAlarms() async {
    if (refreshingAlarms) return false;
    refreshingAlarms=true;
    try {
      if (!await Reminders.allowed()) return false;
      for (final m in medicines) { await Reminders.schedule(uid,m); }
      final l=await db.from('medicine_doses').select().eq('user_id',uid).eq('day',dayKey(DateTime.now()));
      if (mounted) setState(()=>logs=List<RowData>.from(l));
      return true;
    } catch (_) {
      if (mounted) message(context,'Some alarms could not be scheduled. Use Enable / refresh alarms.');
      return false;
    } finally { refreshingAlarms=false; }
  }

  void openReport() => Navigator.push(context,MaterialPageRoute(builder:(_)=>
    MedicineReport(patientId:uid,patientName:name,editable:true)));
  void openSharing() => Navigator.push(context,MaterialPageRoute(builder:(_)=>
    ShareWithDoctor(patientId:uid)));

  String latest(String kind){for(final v in vitals){if(v['kind']==kind)return '${v['value']} ${units(kind)}';}return '-- ${units(kind)}';}
  String units(String kind){if(kind=='Weight')return 'kg';if(kind=='Heart rate')return 'bpm';if(kind=='Blood pressure')return 'mmHg';return 'L';}
  Future<bool> confirmDelete(String title) async => await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text('Delete $title?'),content:const Text('This record will be removed.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]))??false;
  Widget heading(String title,String sub,{Widget? button})=>Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:SectionTitle(title,sub)),if(button!=null)button]);
  Widget gap([double h=14])=>SizedBox(height:h);
  Widget page(List<Widget> children)=>RefreshIndicator(onRefresh:load,child:ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.fromLTRB(20,18,20,28),children:[if(error!=null)Panel(child:Column(children:[Text(error!,style:const TextStyle(color:Colors.red)),TextButton(onPressed:load,child:const Text('Retry'))])),if(loading)const LinearProgressIndicator(),...children]));
  @override Widget build(BuildContext context){
    if (doctor) return DoctorDashboard(userId:uid);
    final pages=[dashboard,medicinePage,activityPage,healthPage,profilePage];
    return Scaffold(body:SafeArea(bottom:false,child:pages[tab]()),bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(i)=>setState(()=>tab=i),destinations:const [
      NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'Home'),
      NavigationDestination(icon:Icon(Icons.medication_outlined),selectedIcon:Icon(Icons.medication),label:'Medicine'),
      NavigationDestination(icon:Icon(Icons.directions_walk),label:'Activity'),
      NavigationDestination(icon:Icon(Icons.favorite_outline),selectedIcon:Icon(Icons.favorite),label:'Health'),
      NavigationDestination(icon:Icon(Icons.person_outline),selectedIcon:Icon(Icons.person),label:'Profile'),
    ]));
  }
  Widget dashboard() => Dashboard(
    userName: name,
    onOpenTab: (index) => setState(() => tab = index),
    activityCard: stepCard(),
    medicineCards: medicines.take(2).map(medicineTile).toList(),
    medicineSummary: '${logs.where((l)=>l['status']=='taken').length} confirmed taken today',
    healthValues: {for (final kind in ['Heart rate', 'Weight', 'Blood pressure', 'Water intake']) kind: latest(kind)},
    onAppointments: () => Navigator.push(context, MaterialPageRoute(builder: (_) => appointmentsScreen())),
    onRefresh: load, loading: loading, error: error,
  );
  Widget metric(String kind,IconData icon,Color c)=>Panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[CircleAvatar(backgroundColor:c.withAlpha(25),child:Icon(icon,color:c)),gap(12),Text(kind,style:const TextStyle(color:muted,fontSize:12)),Text(latest(kind),style:const TextStyle(color:ink,fontSize:18,fontWeight:FontWeight.bold))]));
  Widget stepCard(){final count=tracker.todayCount;final progress=((count??0)/goal).clamp(0.0,1.0).toDouble();return Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF0E5644),Color(0xFF1D9272)]),borderRadius:BorderRadius.circular(26)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('DAILY ACTIVITY',style:TextStyle(color:Colors.white70,fontWeight:FontWeight.w600,letterSpacing:1.4)),gap(),Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(count?.toString()??'--',style:const TextStyle(color:Colors.white,fontSize:46,fontWeight:FontWeight.bold)),const Text('Steps today',style:TextStyle(color:Colors.white)),Text('Goal: $goal steps',style:const TextStyle(color:Colors.white70))])),SizedBox(width:90,height:90,child:Stack(alignment:Alignment.center,children:[SizedBox.expand(child:CircularProgressIndicator(value:progress,strokeWidth:9,color:const Color(0xFFB6F2DA),backgroundColor:Colors.white24)),Text('${(progress*100).round()}%',style:const TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.bold))]))]),gap(),Text(tracker.status,style:const TextStyle(color:Colors.white70)),if(tracker.sub==null)...[gap(8),FilledButton.tonal(onPressed:tracker.connecting?null:tracker.connect,child:const Text('Connect step sensor'))]]));}
  Widget medicineTile(RowData m) {
    final dose=doseFor(m);
    final status=dose==null?'No alarm scheduled today':doseStatus(dose,DateTime.now());
    return Padding(padding:const EdgeInsets.only(bottom:10),
      child:Panel(padding:const EdgeInsets.all(14),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          ListTile(contentPadding:EdgeInsets.zero,
            leading:const CircleAvatar(backgroundColor:Color(0xFFFFEDD9),
              child:Icon(Icons.medication_outlined,color:Colors.orange)),
            title:Text(m['name'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),
            subtitle:Text('${m['dose']} • ${timeLabel(m['hour'] as int,m['minute'] as int)}'),
            trailing:const Icon(Icons.alarm)),
          Text(status,style:TextStyle(color:status=='Taken'?green:muted)),
          if(dose!=null && status!='Scheduled') Wrap(spacing:8,children:[
            OutlinedButton(onPressed:saving?null:()=>recordDose(dose,'taken'),child:const Text('Taken')),
            OutlinedButton(onPressed:saving?null:()=>recordDose(dose,'skipped'),child:const Text('Skipped')),
          ]),
        ])));
  }

  Future<void> recordDose(RowData dose,String status) async {
    if(saving)return;
    setState(()=>saving=true);
    try {
      await Reminders.record(uid,dose['id'] as int,status);
      if(mounted) {
        setState(()=>dose['status']=status);
        message(context,'Saved on this device; will sync when online.');
      }
      await load();
    } catch (_) { if(mounted)message(context,'Unable to complete dose response.'); }
    finally { if(mounted)setState(()=>saving=false); }
  }

  Widget medicinePage()=>page([
    heading('Medicine','Daily ringing alarms and dose history',
      button:IconButton.filled(onPressed:saving?null:()=>editMedicine(),icon:const Icon(Icons.add))),
    gap(),
    if(pendingSync>0) Text('$pendingSync dose response(s) waiting to sync.',style:const TextStyle(color:Colors.orange)),
    if(medicines.isEmpty)const EmptyPanel(Icons.medication_outlined,'Add your prescribed medicine and alarm time.'),
    for(final m in medicines)...[
      medicineTile(m),
      Row(mainAxisAlignment:MainAxisAlignment.end,children:[
        TextButton.icon(onPressed:saving?null:()=>editMedicine(m),icon:const Icon(Icons.edit_outlined),label:const Text('Edit')),
        TextButton.icon(onPressed:saving?null:()async{
          if(await confirmDelete('medicine')&&mounted)await action(()async{
            await Reminders.cancelMedicine(uid,m['id'] as int);
            await db.from('medicines').delete().eq('id',m['id']).eq('user_id',uid);
          },success:'Medicine deleted; past dose history retained');
        },icon:const Icon(Icons.delete_outline),label:const Text('Delete')),
      ]),
    ],
    gap(),
    FilledButton.icon(onPressed:saving?null:enableReminders,icon:const Icon(Icons.alarm),label:const Text('Enable / refresh alarms')),
    gap(),
    OutlinedButton.icon(onPressed:openReport,icon:const Icon(Icons.bar_chart),label:const Text('Medicine report')),
    OutlinedButton.icon(onPressed:openSharing,icon:const Icon(Icons.share),label:const Text('Share with doctor')),
    gap(),
    const Text('Alarms are scheduled for the next 7 days. Open SmartVeda regularly to extend the schedule. Android permissions and battery settings affect delivery.',style:TextStyle(color:muted,fontSize:12)),
  ]);

  Future<void> enableReminders()async{
    if(saving)return;
    setState(()=>saving=true);
    try {
      await Reminders.enable(uid);
      final ok=await refreshAlarms();
      if(mounted)message(context,ok?'Alarm schedule refreshed. Test on your phone.':'Alarm setup incomplete. Check permissions or retry.');
    }catch(_){if(mounted)message(context,'Allow notifications and Alarms & reminders in Android settings.');}
    finally{if(mounted)setState(()=>saving=false);}
  }

  Future<void> editMedicine([RowData? m])async{
    final n=TextEditingController(text:m?['name'] as String? ?? '');final d=TextEditingController(text:m?['dose'] as String? ?? '');
    TimeOfDay time=m==null?TimeOfDay.now():TimeOfDay(hour:m['hour'] as int,minute:m['minute'] as int);
    final result=await showDialog<RowData>(context:context,builder:(c)=>StatefulBuilder(builder:(c,refresh)=>AlertDialog(title:Text(m==null?'Add medicine':'Edit medicine'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:n,maxLength:100,decoration:const InputDecoration(labelText:'Medicine name')),gap(),TextField(controller:d,maxLength:100,decoration:const InputDecoration(labelText:'Prescribed dose',hintText:'e.g. 1 tablet')),gap(),OutlinedButton.icon(onPressed:()async{final chosen=await showTimePicker(context:c,initialTime:time);if(chosen!=null)refresh(()=>time=chosen);},icon:const Icon(Icons.schedule),label:Text(time.format(c)))])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:(){if(n.text.trim().isEmpty||d.text.trim().isEmpty){message(c,'Enter medicine and dose.');return;}Navigator.pop(c,{'name':n.text.trim(),'dose':d.text.trim(),'hour':time.hour,'minute':time.minute});},child:const Text('Save'))])));
    await Future<void>.delayed(const Duration(milliseconds:350));n.dispose();d.dispose();if(result==null||!mounted)return;
    await action(()async{RowData saved;if(m==null){saved=await db.from('medicines').insert({...result,'user_id':uid}).select().single();}else{
      await Reminders.cancelMedicine(uid,m['id'] as int);
      saved=await db.from('medicines').update(result).eq('id',m['id']).eq('user_id',uid).select().single();}
      try{
        if(await Reminders.enabled(uid) && await Reminders.allowed()) await Reminders.schedule(uid,saved);
        else if(mounted)message(context,'Medicine saved. Tap Enable / refresh alarms to schedule it.');
      }catch(_){if(mounted)message(context,'Medicine saved; alarm could not be scheduled. Use Enable / refresh alarms.');}},success:'Medicine saved');
  }
  Future<void> saveSteps() async {
    final steps = tracker.todayCount;
    final today = dayKey(DateTime.now());
    if (steps == null) return;
    await action(() async {
      await db.from('daily_steps').upsert({'user_id':uid,'day':today,'steps':steps},onConflict:'user_id,day');
    },success:'Today’s steps saved');
  }
  Widget activityPage()=>page([const SectionTitle('Activity','Track your steps and daily goal'),gap(),stepCard(),gap(),FilledButton.icon(onPressed:saving||tracker.todayCount==null?null:saveSteps,icon:const Icon(Icons.cloud_upload_outlined),label:const Text('Save today’s steps')),gap(),const Text('Tracking begins when you connect the sensor. Earlier steps are not reconstructed. Save before midnight to keep a daily history.',style:TextStyle(color:muted)),gap(22),const SectionTitle('Step history','Recently saved daily totals'),gap(),if(stepHistory.isEmpty)const EmptyPanel(Icons.bar_chart,'No saved activity yet.'),for(final s in stepHistory)Padding(padding:const EdgeInsets.only(bottom:8),child:Panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(children:[Text(s['day'] as String),const Spacer(),Text('${s['steps']} steps',style:const TextStyle(fontWeight:FontWeight.bold))]),gap(8),LinearProgressIndicator(value:((s['steps'] as int)/goal).clamp(0.0,1.0).toDouble())])))]);
  Widget healthPage()=>page([heading('Personal health','Record your own measurements',button:IconButton.filled(onPressed:saving?null:addVital,icon:const Icon(Icons.add))),gap(),Row(children:[Expanded(child:metric('Heart rate',Icons.favorite_outline,Colors.pink)),const SizedBox(width:12),Expanded(child:metric('Weight',Icons.monitor_weight_outlined,Colors.indigo))]),gap(),Row(children:[Expanded(child:metric('Blood pressure',Icons.monitor_heart_outlined,Colors.orange)),const SizedBox(width:12),Expanded(child:metric('Water intake',Icons.water_drop_outlined,Colors.blue))]),gap(20),const SectionTitle('Records','Latest measurements first'),gap(),if(vitals.isEmpty)const EmptyPanel(Icons.monitor_heart_outlined,'No records yet.'),for(final v in vitals)Padding(padding:const EdgeInsets.only(bottom:8),child:Panel(padding:const EdgeInsets.all(8),child:ListTile(title:Text('${v['kind']}: ${v['value']} ${units(v['kind'] as String)}'),subtitle:Text(dayKey(DateTime.parse(v['created_at'] as String).toLocal())),trailing:IconButton(onPressed:saving?null:()async{if(await confirmDelete('record')&&mounted)await action(()async{await db.from('vitals').delete().eq('id',v['id']).eq('user_id',uid);});},icon:const Icon(Icons.delete_outline))))),gap(),const Text('These are manually entered records, not diagnoses or sensor measurements.',style:TextStyle(color:muted))]);
  Future<void> addVital()async{final value=TextEditingController();String kind='Weight';final record=await showDialog<RowData>(context:context,builder:(c)=>StatefulBuilder(builder:(c,refresh)=>AlertDialog(title:const Text('Add health record'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButton<String>(isExpanded:true,value:kind,items:['Weight','Heart rate','Blood pressure','Water intake'].map((k)=>DropdownMenuItem(value:k,child:Text(k))).toList(),onChanged:(v){if(v!=null)refresh(()=>kind=v);}),gap(),TextField(controller:value,maxLength:50,keyboardType:kind=='Blood pressure'?TextInputType.text:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:units(kind),hintText:kind=='Blood pressure'?'120/80':null))])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:(){final text=value.text.trim();final n=double.tryParse(text);final valid=kind=='Blood pressure'?RegExp(r'^\d{2,3}/\d{2,3}$').hasMatch(text):n!=null&&n.isFinite&&n>0;if(!valid){message(c,'Enter a valid positive measurement.');return;}Navigator.pop(c,{'kind':kind,'value':text});},child:const Text('Save'))])));await Future<void>.delayed(const Duration(milliseconds:350));value.dispose();if(record!=null&&mounted)await action(()async{await db.from('vitals').insert({...record,'user_id':uid});});}
  Widget profilePage() => ProfilePage(
    userName: name, email: widget.user.email ?? '', stepGoal: goal, saving: saving,
    onSave: (newName, newGoal) => action(() async {
      await db.from('profiles').update({'full_name': newName, 'step_goal': newGoal}).eq('user_id', uid);
    }),
    onAppointments: () => Navigator.push(context, MaterialPageRoute(builder: (_) => appointmentsScreen())),
    onActivity: () => setState(() => tab = 2), onSignOut: signOut,
  );
  Future<void> signOut()async{if(refreshingAlarms){message(context,'Alarm refresh in progress. Please try again shortly.');return;}setState(()=>saving=true);try{await Reminders.cancelAll();}catch(_){if(mounted)message(context,'Could not clear local reminders. Check notification settings.');}try{await db.auth.signOut();}catch(_){if(mounted)message(context,'Sign out failed. Try again.');}finally{if(mounted)setState(()=>saving=false);}}
  Widget appointmentsScreen()=>AppointmentsPage(uid:uid);
}

class AppointmentsPage extends StatefulWidget {
  final String uid;
  const AppointmentsPage({super.key,required this.uid});
  @override State<AppointmentsPage> createState()=>_AppointmentsPageState();
}
class _AppointmentsPageState extends State<AppointmentsPage>{
  final db=Supabase.instance.client;
  List<RowData> rows=[];
  bool busy=true;
  String? problem;
  @override void initState(){super.initState();load();}
  Future<void> load()async{
    if(!mounted)return;setState(()=>busy=true);
    try{final data=await db.from('appointments').select().eq('user_id',widget.uid).order('scheduled_at');if(mounted)setState((){rows=List<RowData>.from(data);problem=null;});}
    catch(_){if(mounted)setState(()=>problem='Could not load appointments.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> edit([RowData? row])async{
    final n=TextEditingController(text:row?['title'] as String? ?? ''),notes=TextEditingController(text:row?['notes'] as String? ?? '');
    final now=DateTime.now();DateTime date=row==null?now:DateTime.parse(row['scheduled_at'] as String).toLocal();TimeOfDay time=TimeOfDay.fromDateTime(date);
    final data=await showDialog<RowData>(context:context,builder:(c)=>StatefulBuilder(builder:(c,refresh)=>AlertDialog(title:Text(row==null?'Add appointment':'Edit appointment'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:n,maxLength:100,decoration:const InputDecoration(labelText:'Doctor / appointment')),const SizedBox(height:12),TextField(controller:notes,maxLength:500,maxLines:3,decoration:const InputDecoration(labelText:'Notes')),TextButton.icon(onPressed:()async{final first=DateTime(now.year-1);final last=DateTime(now.year+10);final selected=await showDatePicker(context:c,initialDate:date.isBefore(first)||date.isAfter(last)?now:date,firstDate:first,lastDate:last);if(selected!=null)refresh(()=>date=selected);},icon:const Icon(Icons.calendar_month),label:Text(dayKey(date))),TextButton.icon(onPressed:()async{final selected=await showTimePicker(context:c,initialTime:time);if(selected!=null)refresh(()=>time=selected);},icon:const Icon(Icons.schedule),label:Text(time.format(c)))])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:(){if(n.text.trim().isEmpty){message(c,'Enter appointment name.');return;}final scheduled=DateTime(date.year,date.month,date.day,time.hour,time.minute);Navigator.pop(c,{'title':n.text.trim(),'notes':notes.text.trim(),'scheduled_at':scheduled.toUtc().toIso8601String()});},child:const Text('Save'))])));
    n.dispose();notes.dispose();if(data==null||!mounted)return;
    setState(()=>busy=true);
    try{if(row==null){await db.from('appointments').insert({...data,'user_id':widget.uid});}else{await db.from('appointments').update(data).eq('user_id',widget.uid).eq('id',row['id']);}await load();}
    catch(_){if(mounted){message(context,'Unable to save appointment.');setState(()=>busy=false);}}
  }
  Future<void> remove(RowData row)async{
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Delete appointment?'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]));
    if(ok!=true||!mounted)return;setState(()=>busy=true);
    try{await db.from('appointments').delete().eq('user_id',widget.uid).eq('id',row['id']);await load();}catch(_){if(mounted){message(context,'Could not delete appointment.');setState(()=>busy=false);}}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Appointments')),floatingActionButton:FloatingActionButton(onPressed:busy?null:()=>edit(),child:const Icon(Icons.add)),body:RefreshIndicator(onRefresh:load,child:ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.all(20),children:[const SectionTitle('Doctor visits','Keep your upcoming and past appointments'),const SizedBox(height:16),if(busy)const LinearProgressIndicator(),if(problem!=null)Text(problem!),if(rows.isEmpty&&!busy)const EmptyPanel(Icons.calendar_month,'No appointments recorded.'),for(final row in rows)Padding(padding:const EdgeInsets.only(bottom:12),child:Panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(row['title'] as String,style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),Text('${dayKey(DateTime.parse(row['scheduled_at'] as String).toLocal())} • ${TimeOfDay.fromDateTime(DateTime.parse(row['scheduled_at'] as String).toLocal()).format(context)}',style:const TextStyle(color:muted)),Text(row['notes'] as String),Row(mainAxisAlignment:MainAxisAlignment.end,children:[IconButton(onPressed:busy?null:()=>edit(row),icon:const Icon(Icons.edit_outlined)),IconButton(onPressed:busy?null:()=>remove(row),icon:const Icon(Icons.delete_outline))])]))),const SizedBox(height:60)])));
}
