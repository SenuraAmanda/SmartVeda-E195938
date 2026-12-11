import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ui.dart';

// Counts changes reported by the hardware sensor after tracking starts.
// It cannot reconstruct the steps before SmartVeda was first connected.
class StepTracker extends ChangeNotifier {
  final String userId;
  StepTracker(this.userId);
  int? count;
  String status='Connect your phone step sensor';
  bool connecting=false, disposed=false;
  StreamSubscription<StepCount>? sub;
  SharedPreferences? prefs;
  String? date;
  int? lastRaw;
  int total=0;
  String key(String suffix)=>'smartveda.$userId.$suffix';
  void notify(){if(!disposed)notifyListeners();}
  Future<void> connect() async {
    if(connecting||sub!=null||disposed)return;
    connecting=true;notify();
    try{
      if (!(await Permission.activityRecognition.request()).isGranted){status='Physical activity permission denied';return;}
      if(disposed)return;
      prefs=await SharedPreferences.getInstance();
      final today=dayKey(DateTime.now());
      date=prefs!.getString(key('date'));
      lastRaw=prefs!.getInt(key('raw'));
      total=prefs!.getInt(key('total'))??0;
      if(date==today)count=total;
      status='Waiting for sensor data…';
      if(disposed)return;
      sub=Pedometer.stepCountStream.listen(onStep,onError:(Object e){status='Step sensor unavailable. Try a physical phone.';sub?.cancel();sub=null;notify();});
    }catch(_){status='Unable to connect step sensor';}
    finally{connecting=false;notify();}
  }
  void onStep(StepCount event){
    if(disposed)return;
    final today=dayKey(DateTime.now());
    final raw=event.steps;
    if(date!=today){date=today;total=0;lastRaw=raw;}
    else if(lastRaw!=null && raw>=lastRaw!){total+=raw-lastRaw!;}
    // A lower raw reading indicates a sensor reset or reboot. Re-baseline.
    lastRaw=raw;count=total;status='Phone sensor connected';
    final store=prefs;
    if(store!=null){unawaited(store.setString(key('date'),today));unawaited(store.setInt(key('raw'),raw));unawaited(store.setInt(key('total'),total));}
    notify();
  }
  int? get todayCount=>date==dayKey(DateTime.now())?count:null;
  @override void dispose(){disposed=true;sub?.cancel();super.dispose();}
}
