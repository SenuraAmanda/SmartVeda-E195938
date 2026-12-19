import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alarm/alarm.dart';
import 'package:alarm/utils/alarm_set.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'notifications.dart';
import 'steps.dart';
import 'ui.dart';
import 'dashboard.dart';
import 'profile.dart';
import 'medicine_report.dart';
import 'doctor_dashboard.dart';
import 'medicine_editor.dart';
import 'medicine_schedule.dart';
import 'health_profile.dart';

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
  bool foreground = true;
  RowData healthProfile = {};
  double waterTodayMl = 0;
  String day=dayKey(DateTime.now());
  String get uid=>widget.user.id;
  @override void initState(){
    super.initState();
    name=(widget.user.userMetadata?['full_name'] as String?)??'Member';
    tracker=StepTracker(uid)..addListener(onSteps);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && foreground && !doctor) unawaited(tracker.connect());
    });
    clock = Timer.periodic(const Duration(seconds:30), (_) {
      if (!mounted || !foreground) return;
      if (!doctor) unawaited(tracker.connect());
      final today = dayKey(DateTime.now());
      if (day != today) {
        day = today;
        unawaited(load());
      } else {
        setState(() {});
      }
    });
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
      if (row['kind'] == 'appointment') {
        await showDialog<void>(
          context: context, barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.alarm, size: 48),
            title: const Text('Doctor appointment'),
            content: Text('Appointment: ${DateTime.parse(row['scheduled_at'] as String).toLocal()}'),
            actions: [
              FilledButton(onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Stop alarm')),
            ],
          ),
        );
        await Alarm.stop(alarm.id);
        return;
      }
      final choice=await showDialog<String>(context:context,barrierDismissible:false,
        builder:(c)=>PopScope(canPop:false,child:Dialog.fullscreen(
          child:Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(
            padding:const EdgeInsets.all(28),
            child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
              const CircleAvatar(radius:58,backgroundColor:Color(0xFFD8EFE4),
                child:Icon(Icons.alarm,size:60,color:green)),
              const SizedBox(height:24),
              Text('Medicine alarm',style:TextStyle(fontSize:30,fontWeight:FontWeight.bold,color: Theme.of(c).colorScheme.onSurface)),
              const SizedBox(height:18),
              Text('${row['medicine_name']}',textAlign:TextAlign.center,
                style:const TextStyle(fontSize:25,fontWeight:FontWeight.bold)),
              Text('${row['dose']}',style:TextStyle(fontSize:18,color: Theme.of(c).colorScheme.onSurfaceVariant)),
               Text('Scheduled: ${TimeOfDay.fromDateTime(DateTime.parse(row['scheduled_at'] as String).toLocal()).format(c)}',
                 style:TextStyle(fontSize:16,color: Theme.of(c).colorScheme.onSurfaceVariant)),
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
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground && mounted) {
      if (!doctor) unawaited(tracker.connect());
      setState(() {});
      unawaited(checkRinging());
      unawaited(load());
    }
  }
  @override void dispose(){clock?.cancel();alarmSubscription?.cancel();WidgetsBinding.instance.removeObserver(this);tracker.removeListener(onSteps);tracker.dispose();super.dispose();}
  Future<void> load() async {
    if(!mounted)return;
    setState((){loading=true;error=null;});
    String stage = "dose sync";
    try{
      pendingSync=await Reminders.flush(uid);
      stage = "approved_doctors";
      final role=await db.from('approved_doctors').select('user_id').eq('user_id',uid).maybeSingle();
      if (!mounted) return;
      if (role!=null) {
        setState(()=>doctor=true);
        return;
      }
      if (doctor) setState(()=>doctor=false);
      stage = "profiles";
      final profile=await db.from('profiles').select().eq('user_id',uid).maybeSingle();
      if(profile==null){await db.from('profiles').insert({'user_id':uid,'full_name':name,'step_goal':goal});}
      stage = "profile_health";
      final personal=await db.from('profile_health').select().eq('user_id',uid).maybeSingle();
      final now=DateTime.now();
      final midnight=DateTime(now.year,now.month,now.day);
      stage = "vitals / water intake";
      final water=await db.from('vitals').select('value').eq('user_id',uid).eq('kind','Water intake')
        .gte('created_at',midnight.toUtc().toIso8601String())
        .lt('created_at',DateTime(now.year,now.month,now.day+1).toUtc().toIso8601String());
      double totalWater=0;
      for(final row in water){final v=double.tryParse(row['value'].toString());if(v!=null&&v.isFinite&&v>0)totalWater+=v*1000;}
      stage = "medicines";
      final m=await db.from('medicines').select().eq('user_id',uid).order('hour').order('minute');
      stage = "medicine_doses";
      final l=await db.from('medicine_doses').select().eq('user_id',uid).eq('day',dayKey(DateTime.now()));
      stage = "vitals";
      final v=await db.from('vitals').select().eq('user_id',uid).order('created_at',ascending:false).limit(100);
      stage = "daily_steps";
      final s=await db.from('daily_steps').select().eq('user_id',uid).order('day',ascending:false).limit(30);
      if(!mounted)return;
      setState((){if(profile!=null){name=profile['full_name'] as String;goal=profile['step_goal'] as int;}healthProfile=personal??{};waterTodayMl=totalWater;medicines=List<RowData>.from(m);logs=List<RowData>.from(l);vitals=List<RowData>.from(v);stepHistory=List<RowData>.from(s);});
      if (mounted && await Reminders.enabled(uid) && !refreshingAlarms && !saving) { unawaited(refreshAlarms().then<void>((_) {})); }
    } on PostgrestException catch (e) {
      debugPrint('Database error [$stage]: ${e.code} ${e.message}');
      if (mounted) setState(() => error =
          'Unable to load $stage. Database code: ${e.code ?? "unknown"}. Check setup and pull down to retry.');
    } catch (e) {
      debugPrint('Load error [$stage]: ${e.runtimeType}: $e');
      if (mounted) setState(() => error =
          'Unable to load $stage. Check the connection and pull down to retry.');
    }
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> action(Future<void> Function() work,{String success='Saved'}) async {
    if(saving || refreshingAlarms) { if(mounted) message(context,'Alarm refresh is in progress. Try again shortly.'); return; }
    setState(()=>saving=true);
    try{await work();if(mounted){message(context,success);await load();}}
    catch(_){if(mounted)message(context,'Could not complete this action. Check your connection and try again.');}
    finally{if(mounted)setState(()=>saving=false);}
  }
  List<RowData> dosesFor(RowData m) {
    return logs.where((l)=>l['medicine_id']==m['id']).toList()
      ..sort((a,b)=>DateTime.parse(a['scheduled_at'] as String)
          .compareTo(DateTime.parse(b['scheduled_at'] as String)));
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

  Future<void> openReport() async {
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>MedicineReport(patientId:uid,patientName:name,editable:true)));
    if(mounted) await load();
  }
  void openSharing() => Navigator.push(context,MaterialPageRoute(builder:(_)=>
    ShareWithDoctor(patientId:uid)));

  String latest(String kind){
    if(kind=='Water intake')return '${(waterTodayMl/1000).toStringAsFixed(2)} L today';
    if(kind=='Weight'&&healthProfile['weight_kg']!=null)return "${healthProfile['weight_kg']} kg";
    for(final v in vitals){if(v['kind']==kind)return '${v['value']} ${units(kind)}';}return '-- ${units(kind)}';}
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
    wellnessCard: wellness(),
    stockWarning: stockAlert(),
    medicineCards: medicines.where((m)=>scheduledOn(m,DateTime.now())||dosesFor(m).isNotEmpty).take(3).map(medicineTile).toList(),
    medicineSummary: '${logs.where((l)=>l['status']=='taken').length} confirmed taken today',
    healthValues: {for (final kind in ['Heart rate', 'Weight', 'Blood pressure', 'Water intake']) kind: latest(kind)},
    onAppointments: () => Navigator.push(context, MaterialPageRoute(builder: (_) => appointmentsScreen())),
    onRefresh: load, loading: loading, error: error,
    onMedicineReport: openReport,
  );
  Widget metric(String kind,IconData icon,Color c)=>Panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[CircleAvatar(backgroundColor:c.withAlpha(25),child:Icon(icon,color:c)),gap(12),Text(kind,style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),Text(latest(kind),style:TextStyle(color: Theme.of(context).colorScheme.onSurface,fontSize:18,fontWeight:FontWeight.bold))]));
  Widget stepCard(){final count=tracker.todayCount;final progress=((count??0)/goal).clamp(0.0,1.0).toDouble();return Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF0E5644),Color(0xFF1D9272)]),borderRadius:BorderRadius.circular(26)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('DAILY ACTIVITY',style:TextStyle(color:Colors.white70,fontWeight:FontWeight.w600,letterSpacing:1.4)),gap(),Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(count?.toString()??'--',style:const TextStyle(color:Colors.white,fontSize:46,fontWeight:FontWeight.bold)),const Text('Steps today',style:TextStyle(color:Colors.white)),Text('Goal: $goal steps',style:const TextStyle(color:Colors.white70))])),SizedBox(width:90,height:90,child:Stack(alignment:Alignment.center,children:[SizedBox.expand(child:CircularProgressIndicator(value:progress,strokeWidth:9,color:const Color(0xFFB6F2DA),backgroundColor:Colors.white24)),Text('${(progress*100).round()}%',style:const TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.bold))]))]),gap(),Text(tracker.status,style:const TextStyle(color:Colors.white70)),if(!tracker.connected&&!tracker.connecting)...[gap(8),FilledButton.tonal(onPressed:()=>tracker.connect(requestPermission:true),child:const Text('Allow Health Connect'))]]));}
  bool lowStock(RowData m) {
    final stock=m['stock_quantity'] as int?;
    return stock!=null && stock<=(m['low_stock_threshold'] as int? ?? 5);
  }
  Widget? stockAlert() {
    final low=medicines.where(lowStock).toList();
    if(low.isEmpty)return null;
    return Panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Row(children:[Icon(Icons.warning_amber_rounded,color:Colors.orange),SizedBox(width:8),Expanded(child:Text('Low medicine stock',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)))]),
      for(final m in low) ListTile(contentPadding:EdgeInsets.zero,title:Text(m['name'].toString()),subtitle:Text("${m['stock_quantity']} units remaining"),trailing:TextButton(onPressed:saving?null:()=>updateStock(m),child:const Text('Update stock'))),
      Text('Check your supply and contact your pharmacy or prescriber if needed.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
    ]));
  }

  Future<void> updateStock(RowData medicine) async {
    final c=TextEditingController(text:medicine['stock_quantity']?.toString()??'');
    final amount=await showDialog<int>(context:context,builder:(dialog)=>AlertDialog(
      title:const Text('Update remaining stock'),
      content:TextField(controller:c,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Current stock (units)')),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('Cancel')),
        FilledButton(onPressed:(){final n=int.tryParse(c.text.trim());if(n==null||n<0||n>1000000){message(dialog,'Enter a whole number between 0 and 1000000.');return;}Navigator.pop(dialog,n);},child:const Text('Save'))],
    ));
    await Future<void>.delayed(const Duration(milliseconds:350));c.dispose();
    if(amount==null||!mounted)return;
    await action(()async{await db.from('medicines').update({'stock_quantity':amount}).eq('user_id',uid).eq('id',medicine['id']);},success:'Stock updated');
  }

  Future<void> editHealthProfile() async {
    final result=await Navigator.push<RowData>(context,MaterialPageRoute(builder:(_)=>HealthProfilePage(values:healthProfile)));
    if(result==null||!mounted)return;
    await action(()async{await db.from('profile_health').upsert({...result,'user_id':uid},onConflict:'user_id');},success:'Health profile saved');
  }

  Future<void> logWater() async {
    final c=TextEditingController(text:'250');
    final amount=await showDialog<int>(context:context,builder:(dialog)=>AlertDialog(title:const Text('Log water consumed'),content:TextField(controller:c,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Amount (mL)')),actions:[
      TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('Cancel')),
      FilledButton(onPressed:(){final v=int.tryParse(c.text.trim());if(v==null||v<1||v>5000){message(dialog,'Enter a valid amount in mL.');return;}Navigator.pop(dialog,v);},child:const Text('Save')),
    ]));
    await Future<void>.delayed(const Duration(milliseconds:350));c.dispose();
    if(amount==null||!mounted)return;
    await action(()async{await db.from('vitals').insert({'user_id':uid,'kind':'Water intake','value':(amount/1000).toString()});},success:'Water intake logged');
  }

  Widget wellness() {
    final steps=tracker.todayCount;
    final height=healthProfile['height_cm'] as num?;
    final weight=healthProfile['weight_kg'] as num?;
    final km=estimatedDistanceKm(steps,height);
    final kcal=estimatedWalkingCalories(steps,height,weight);
    final waterGoal=healthProfile['water_goal_ml'] as int?;
    final remaining=waterGoal==null?null:(waterGoal-waterTodayMl).clamp(0,waterGoal).round();
    return Panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Activity & hydration',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const SizedBox(height:10),
      Row(children:[
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Icon(Icons.local_fire_department_outlined,color:Colors.orange),
          Text(kcal==null?'-- kcal':'${kcal.round()} kcal',style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
          Text('Estimated active calories',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
        ])),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Icon(Icons.directions_walk,color:green),
          Text(km==null?'-- km':'${km.toStringAsFixed(2)} km',style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
          Text('Estimated distance',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
        ])),
      ]),
      if(height==null||weight==null)TextButton(onPressed:saving?null:editHealthProfile,child:const Text('Add height and weight in Profile')),
      const Divider(),
      const Text('Daily water',style:TextStyle(fontWeight:FontWeight.bold)),
      Text(waterGoal==null?'${waterTodayMl.round()} mL logged • Set your own daily goal':'${waterTodayMl.round()} / $waterGoal mL • $remaining mL remaining'),
      if(waterGoal!=null)...[const SizedBox(height:8),LinearProgressIndicator(value:(waterTodayMl/waterGoal).clamp(0.0,1.0).toDouble())],
      Wrap(spacing:8,children:[
        FilledButton.tonalIcon(onPressed:saving?null:logWater,icon:const Icon(Icons.water_drop_outlined),label:const Text('Log water')),
        TextButton(onPressed:saving?null:editHealthProfile,child:const Text('Edit goal')),
      ]),
      Text('Walking calories and distance are approximate. Water remaining is based on your chosen goal, not a sensor reading or a medical recommendation.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
    ]));
  }

  Widget medicineTile(RowData m) {
    final doses=dosesFor(m);
    final times=doseTimes(m).map((v)=>doseTimeLabel(context,v)).join(', ');
    return Padding(padding:const EdgeInsets.only(bottom:10),
      child:Panel(padding:const EdgeInsets.all(14),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          ListTile(contentPadding:EdgeInsets.zero,
            leading:const CircleAvatar(backgroundColor:Color(0xFFFFEDD9),
              child:Icon(Icons.medication_outlined,color:Colors.orange)),
            title:Text(m['name'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),
            subtitle:Text('${m['condition_name']??''}\n${m['dose']} • $times\n${frequencyLabel(m)}'),
            trailing:const Icon(Icons.alarm)),
          if(m['stock_quantity']!=null) Text("Stock: ${m['stock_quantity']} units${lowStock(m)?' • LOW STOCK':''}",style:TextStyle(color:lowStock(m)?Colors.orange:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w600)),
          if(doses.isEmpty) Text(scheduledOn(m,DateTime.now())
              ?'No alarm scheduled today':'Not scheduled today',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          for(final dose in doses) ...[
            const Divider(),
            Row(children:[
              Expanded(child:Text(TimeOfDay.fromDateTime(
                DateTime.parse(dose['scheduled_at'] as String).toLocal()).format(context),
                style:const TextStyle(fontWeight:FontWeight.bold))),
              Text(doseStatus(dose,DateTime.now()),style:TextStyle(
                color:dose['status']=='taken'?Theme.of(context).colorScheme.primary:Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
            if(!DateTime.parse(dose['scheduled_at'] as String).isAfter(DateTime.now()))
              Wrap(spacing:8,children:[
                OutlinedButton(onPressed:saving?null:()=>recordDose(dose,'taken'),child:const Text('Taken')),
                OutlinedButton(onPressed:saving?null:()=>recordDose(dose,'skipped'),child:const Text('Skipped')),
              ]),
          ],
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
    heading('Medicine','Repeat alarms, stock and dose history',
      button:IconButton.filled(onPressed:saving?null:()=>editMedicine(),icon:const Icon(Icons.add))),
    gap(),
    if(stockAlert()!=null) ...[stockAlert()!,gap()],
    if(pendingSync>0) Text('$pendingSync dose response(s) waiting to sync.',style:const TextStyle(color:Colors.orange)),
    if(medicines.isEmpty)const EmptyPanel(Icons.medication_outlined,'Add your prescribed medicine and alarm time.'),
    for(final m in medicines)...[
      medicineTile(m),
      Wrap(alignment:WrapAlignment.end,children:[
        TextButton(onPressed:saving?null:()=>updateStock(m),child:const Text('Stock')),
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
    OutlinedButton.icon(onPressed:openReport,icon:const Icon(Icons.bar_chart),label:const Text('My medicine report')),
    OutlinedButton.icon(onPressed:openSharing,icon:const Icon(Icons.share),label:const Text('Optional: share with doctor')),
    gap(),
    Text('Daily alarms are scheduled 14 days ahead, weekly 35 days and monthly 93 days. Custom dates are scheduled individually. Open SmartVeda regularly to extend recurring alarms. Android permissions and battery settings affect delivery.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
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
    final result=await Navigator.push<RowData>(context,MaterialPageRoute(builder:(_)=>MedicineEditor(medicine:m)));
    if(result==null||!mounted)return;
    await action(()async{
      RowData saved;
      if(m==null){
        saved=await db.from('medicines').insert({...result,'user_id':uid}).select().single();
      }else{
        // Avoid overwriting concurrent dose-related stock changes if the quantity was not edited.
        if(result['stock_quantity']==m['stock_quantity'])result.remove('stock_quantity');
        final scheduleFields=['condition_name','name','dose','frequency','weekly_days','monthly_day','custom_days','hour','minute','dose_times','units_per_dose'];
        final changed=scheduleFields.any((key)=>result[key].toString()!=m[key].toString());
        if(changed)await Reminders.cancelMedicine(uid,m['id'] as int);
        saved=await db.from('medicines').update(result).eq('id',m['id']).eq('user_id',uid).select().single();
      }
      try{
        if(await Reminders.enabled(uid)&&await Reminders.allowed())await Reminders.schedule(uid,saved);
        else if(mounted)message(context,'Medicine saved. Tap Enable / refresh alarms.');
      }catch(_){if(mounted)message(context,'Medicine saved; some alarms could not be scheduled. Refresh alarms to retry.');}
    },success:'Medicine saved');
  }
  Future<void> saveSteps() async {
    final steps = tracker.todayCount;
    final today = dayKey(DateTime.now());
    if (steps == null) return;
    await action(() async {
      await db.from('daily_steps').upsert({'user_id':uid,'day':today,'steps':steps},onConflict:'user_id,day');
    },success:'Today’s steps saved');
  }
  Widget activityPage()=>page([const SectionTitle('Activity','Track your steps and daily goal'),gap(),stepCard(),gap(),wellness(),gap(),FilledButton.icon(onPressed:saving||tracker.todayCount==null?null:saveSteps,icon:const Icon(Icons.cloud_upload_outlined),label:const Text('Save today’s steps')),gap(),Text('Today’s steps are read automatically from Health Connect when the app is open. Only steps recorded in Health Connect are available. Save before midnight to keep a daily history.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),gap(22),const SectionTitle('Step history','Recently saved daily totals'),gap(),if(stepHistory.isEmpty)const EmptyPanel(Icons.bar_chart,'No saved activity yet.'),for(final s in stepHistory)Padding(padding:const EdgeInsets.only(bottom:8),child:Panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(children:[Text(s['day'] as String),const Spacer(),Text('${s['steps']} steps',style:const TextStyle(fontWeight:FontWeight.bold))]),gap(8),LinearProgressIndicator(value:((s['steps'] as int)/goal).clamp(0.0,1.0).toDouble())])))]);
  Widget healthPage()=>page([heading('Personal health','Record your own measurements',button:IconButton.filled(onPressed:saving?null:addVital,icon:const Icon(Icons.add))),gap(),Row(children:[Expanded(child:metric('Heart rate',Icons.favorite_outline,Colors.pink)),const SizedBox(width:12),Expanded(child:metric('Weight',Icons.monitor_weight_outlined,Colors.indigo))]),gap(),Row(children:[Expanded(child:metric('Blood pressure',Icons.monitor_heart_outlined,Colors.orange)),const SizedBox(width:12),Expanded(child:metric('Water intake',Icons.water_drop_outlined,Colors.blue))]),gap(20),const SectionTitle('Records','Latest measurements first'),gap(),if(vitals.isEmpty)const EmptyPanel(Icons.monitor_heart_outlined,'No records yet.'),for(final v in vitals)Padding(padding:const EdgeInsets.only(bottom:8),child:Panel(padding:const EdgeInsets.all(8),child:ListTile(title:Text('${v['kind']}: ${v['value']} ${units(v['kind'] as String)}'),subtitle:Text(dayKey(DateTime.parse(v['created_at'] as String).toLocal())),trailing:IconButton(onPressed:saving?null:()async{if(await confirmDelete('record')&&mounted)await action(()async{await db.from('vitals').delete().eq('id',v['id']).eq('user_id',uid);});},icon:const Icon(Icons.delete_outline))))),gap(),Text('These are manually entered records, not diagnoses or sensor measurements.',style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))]);
  Future<void> addVital()async{final value=TextEditingController();String kind='Weight';final record=await showDialog<RowData>(context:context,builder:(c)=>StatefulBuilder(builder:(c,refresh)=>AlertDialog(title:const Text('Add health record'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButton<String>(isExpanded:true,value:kind,items:['Weight','Heart rate','Blood pressure','Water intake'].map((k)=>DropdownMenuItem(value:k,child:Text(k))).toList(),onChanged:(v){if(v!=null)refresh(()=>kind=v);}),gap(),TextField(controller:value,maxLength:50,keyboardType:kind=='Blood pressure'?TextInputType.text:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:units(kind),hintText:kind=='Blood pressure'?'120/80':null))])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:(){final text=value.text.trim();final n=double.tryParse(text);final valid=kind=='Blood pressure'?RegExp(r'^\d{2,3}/\d{2,3}$').hasMatch(text):n!=null&&n.isFinite&&n>0;if(!valid){message(c,'Enter a valid positive measurement.');return;}Navigator.pop(c,{'kind':kind,'value':text});},child:const Text('Save'))])));await Future<void>.delayed(const Duration(milliseconds:350));value.dispose();if(record!=null&&mounted)await action(()async{await db.from('vitals').insert({...record,'user_id':uid});});}
  Widget profilePage() => ProfilePage(
    userName: name, email: widget.user.email ?? '', stepGoal: goal, saving: saving,
    health: healthProfile, onHealthEdit: editHealthProfile,
    onSave: (newName, newGoal) => action(() async {
      await db.from('profiles').update({'full_name': newName, 'step_goal': newGoal}).eq('user_id', uid);
    }),
    onAppointments: () => Navigator.push(context, MaterialPageRoute(builder: (_) => appointmentsScreen())),
    onActivity: () => setState(() => tab = 2), onSignOut: signOut, onMedicineReport: openReport,
  );
  Future<void> signOut()async{if(refreshingAlarms){message(context,'Alarm refresh in progress. Please try again shortly.');return;}setState(()=>saving=true);try{await Reminders.cancelAll();}catch(_){if(mounted)message(context,'Could not clear local reminders. Check notification settings.');}try{await db.auth.signOut();}catch(_){if(mounted)message(context,'Sign out failed. Try again.');}finally{if(mounted)setState(()=>saving=false);}}
  Widget appointmentsScreen()=>AppointmentsPage(uid:uid);
}

class AppointmentsPage extends StatefulWidget {
  final String uid;
  const AppointmentsPage({super.key, required this.uid});
  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  final db = Supabase.instance.client;
  List<RowData> rows = [];
  Set<int> scheduledIds = {};
  bool busy = true;
  String? problem;
  static const offsets = <int, String>{
    0: 'At appointment time',
    15: '15 minutes before',
    30: '30 minutes before',
    60: '1 hour before',
    1440: '1 day before',
  };

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() => busy = true);
    try {
      final data = await db.from('appointments').select()
          .eq('user_id', widget.uid).order('scheduled_at');
      final ids = <int>{};
      try {
        await Reminders.init();
        for (final alarm in await Alarm.getAlarms()) {
          final payload = Reminders.payload(alarm);
          if (payload?['kind'] == 'appointment' &&
              payload?['user_id'] == widget.uid) {
            ids.add(alarm.id);
          }
        }
      } catch (e) {
        debugPrint('Appointment alarm lookup failed: $e');
      }
      if (mounted) setState(() {
        rows = List<RowData>.from(data);
        scheduledIds = ids;
        problem = null;
      });
    } catch (e) {
      debugPrint('Appointment load: $e');
      if (mounted) setState(() => problem = 'Could not load appointments.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([RowData? row]) async {
    final data = await Navigator.push<RowData>(
      context, MaterialPageRoute(builder: (_) => _AppointmentEditor(row: row)),
    );
    if (data == null || !mounted) return;
    setState(() => busy = true);
    try {
      final RowData saved;
      if (row == null) {
        saved = await db.from('appointments')
            .insert({...data, 'user_id': widget.uid}).select().single();
      } else {
        saved = await db.from('appointments').update(data)
            .eq('user_id', widget.uid).eq('id', row['id']).select().single();
      }
      try {
        // Remove the old alarm when the appointment time changes.
        await Reminders.cancelAppointment(saved['id'] as int);
        final ok = await Reminders.scheduleAppointment(saved);
        if (mounted) {
          message(context, ok ? 'Appointment saved. Alarm scheduled.'
              : 'Appointment saved, but alarm not scheduled. Check time and permissions.');
        }
      } catch (e) {
        debugPrint('Appointment scheduling: $e');
        if (mounted) message(context, 'Appointment saved. Alarm setup failed. Tap Enable alarm to retry.');
      }
      await load();
    } catch (e) {
      debugPrint('Appointment save: $e');
      if (mounted) message(context, 'Unable to save appointment. Check database setup.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> enableAlarm(RowData row) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final ok = await Reminders.scheduleAppointment(row);
      if (mounted) message(context, ok ? 'Appointment alarm scheduled.'
          : 'Alarm not scheduled. Check permissions and reminder time.');
      await load();
    } catch (e) {
      debugPrint('Appointment alarm: $e');
      if (mounted) message(context, 'Unable to schedule alarm.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(RowData row) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('Delete appointment?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
      ],
    ));
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await Reminders.cancelAppointment(row['id'] as int);
      await db.from('appointments').delete()
          .eq('user_id', widget.uid).eq('id', row['id']);
      await load();
      if (mounted) message(context, 'Appointment and alarm removed.');
    } catch (e) {
      debugPrint('Appointment deletion: $e');
      if (mounted) message(context, 'Could not finish deleting. Refresh and check alarm status.');
      await load();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget appointmentCard(RowData row) {
    final when = DateTime.parse(row['scheduled_at'] as String).toLocal();
    final reminder = Reminders.appointmentReminderTime(row);
    final id = Reminders.appointmentId(row['id'] as int);
    final armed = scheduledIds.contains(id);
    final future = reminder.isAfter(DateTime.now());
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(row['title'] as String, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        Text('${dayKey(when)} • ${TimeOfDay.fromDateTime(when).format(context)}'),
        if ((row['notes'] as String).isNotEmpty) Text(row['notes'] as String),
        const Divider(),
        Text('Reminder: ${offsets[row['reminder_minutes'] ?? 0] ?? 'At appointment time'}'),
        Text('${dayKey(reminder)} • ${TimeOfDay.fromDateTime(reminder).format(context)}'),
        Text(armed ? 'Alarm registered on this phone'
            : future ? 'Alarm not scheduled on this phone' : 'Reminder time passed',
          style: TextStyle(color: armed ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurfaceVariant)),
        Wrap(spacing: 8, children: [
          if (future && !armed) TextButton.icon(onPressed: busy ? null : () => enableAlarm(row),
            icon: const Icon(Icons.alarm_add), label: const Text('Enable alarm')),
          TextButton.icon(onPressed: busy ? null : () => edit(row),
            icon: const Icon(Icons.edit_outlined), label: const Text('Edit')),
          TextButton.icon(onPressed: busy ? null : () => remove(row),
            icon: const Icon(Icons.delete_outline), label: const Text('Delete')),
        ]),
      ])),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Doctor appointments')),
    floatingActionButton: FloatingActionButton(
      onPressed: busy ? null : () => edit(), child: const Icon(Icons.add)),
    body: RefreshIndicator(onRefresh: load, child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        const SectionTitle('Doctor visits', 'Appointment alarms and visit history'),
        const SizedBox(height: 16),
        if (busy) const LinearProgressIndicator(),
        if (problem != null) Text(problem!),
        if (rows.isEmpty && !busy) const EmptyPanel(Icons.calendar_month, 'No appointments recorded.'),
        for (final row in rows) appointmentCard(row),
        const SizedBox(height: 60),
      ],
    )),
  );
}

class _AppointmentEditor extends StatefulWidget {
  final RowData? row;
  const _AppointmentEditor({this.row});
  @override
  State<_AppointmentEditor> createState() => _AppointmentEditorState();
}

class _AppointmentEditorState extends State<_AppointmentEditor> {
  late final TextEditingController title;
  late final TextEditingController notes;
  late DateTime date;
  late TimeOfDay time;
  late int offset;

  @override
  void initState() {
    super.initState();
    title = TextEditingController(text: widget.row?['title'] as String? ?? '');
    notes = TextEditingController(text: widget.row?['notes'] as String? ?? '');
    date = widget.row == null ? DateTime.now().add(const Duration(minutes: 5))
        : DateTime.parse(widget.row!['scheduled_at'] as String).toLocal();
    time = TimeOfDay.fromDateTime(date);
    offset = widget.row?['reminder_minutes'] as int? ?? 0;
    if (!_AppointmentsPageState.offsets.containsKey(offset)) offset = 0;
  }

  @override
  void dispose() {
    title.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 1);
    final last = DateTime(now.year + 10);
    final selected = await showDatePicker(context: context,
      initialDate: date.isBefore(first) || date.isAfter(last) ? now : date,
      firstDate: first, lastDate: last);
    if (selected != null && mounted) setState(() => date = selected);
  }

  Future<void> pickTime() async {
    final selected = await showTimePicker(context: context, initialTime: time);
    if (selected != null && mounted) setState(() => time = selected);
  }

  void save() {
    if (title.text.trim().isEmpty) {
      message(context, 'Enter doctor or appointment name.');
      return;
    }
    final scheduled = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!scheduled.subtract(Duration(minutes: offset)).isAfter(DateTime.now())) {
      message(context, 'Choose a future reminder time.');
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'title': title.text.trim(), 'notes': notes.text.trim(),
      'scheduled_at': scheduled.toUtc().toIso8601String(),
      'reminder_minutes': offset,
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.row == null ? 'Add appointment' : 'Edit appointment')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      TextField(controller: title, maxLength: 100,
        decoration: const InputDecoration(labelText: 'Doctor / appointment name')),
      const SizedBox(height: 12),
      TextField(controller: notes, maxLength: 500, maxLines: 3,
        decoration: const InputDecoration(labelText: 'Notes')),
      ListTile(leading: const Icon(Icons.calendar_month), title: Text(dayKey(date)), onTap: pickDate),
      ListTile(leading: const Icon(Icons.schedule), title: Text(time.format(context)), onTap: pickTime),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
        initialValue: offset,
        decoration: const InputDecoration(labelText: 'Remind me before'),
        items: _AppointmentsPageState.offsets.entries.map((entry) =>
          DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
        onChanged: (value) { if (value != null) setState(() => offset = value); },
      ),
      const SizedBox(height: 16),
      const Text('Alarm sound and vibration will be used if phone permissions allow.'),
      const SizedBox(height: 16),
      FilledButton.icon(onPressed: save, icon: const Icon(Icons.alarm), label: const Text('Save appointment & alarm')),
    ]),
  );
}
