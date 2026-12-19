import 'package:flutter_test/flutter_test.dart';
import 'package:smartveda/medicine_schedule.dart';
import 'package:smartveda/health_profile.dart';

void main() {
  final now=DateTime(2026,12,11,10);
  final base=<String,dynamic>{'hour':8,'minute':0,'schedule_start':'2026-12-11'};
  test('Daily schedule skips elapsed time',(){
    final list=nextAlarms({...base,'frequency':'daily'},now);
    expect(list.first,DateTime(2026,12,12,8));
  });
  test('Weekly schedule only selected weekdays',(){
    final list=nextAlarms({...base,'frequency':'weekly','weekly_days':[1,3]},now);
    expect(list,isNotEmpty);
    expect(list.every((d)=>d.weekday==1||d.weekday==3),isTrue);
  });
  test('Monthly schedule skips months without day 31',(){
    final list=nextAlarms({...base,'frequency':'monthly','monthly_day':31},DateTime(2027,1,1));
    expect(list.contains(DateTime(2027,1,31,8)),isTrue);
    expect(list.contains(DateTime(2027,3,31,8)),isTrue);
    expect(list.any((d)=>d.month==2),isFalse);
  });
  test('Custom calendar schedules selected future dates only',(){
    final list=nextAlarms({...base,'frequency':'custom','custom_days':['2026-12-11','2026-12-15','2027-05-01']},now);
    expect(list,[DateTime(2026,12,15,8),DateTime(2027,5,1,8)]);
  });
  test('Multiple dose times are sorted, distinct and skip elapsed times',(){
    final list=nextAlarms({...base,'frequency':'daily','dose_times':[1200,480,780,780]},now);
    expect(list.take(3).toList(),[DateTime(2026,12,11,13),DateTime(2026,12,11,20),DateTime(2026,12,12,8)]);
  });
  test('Custom selected dates support multiple times',(){
    final list=nextAlarms({...base,'frequency':'custom','custom_days':['2026-12-12','2026-12-14'],'dose_times':[435,1245]},now);
    expect(list,[DateTime(2026,12,12,7,15),DateTime(2026,12,12,20,45),DateTime(2026,12,14,7,15),DateTime(2026,12,14,20,45)]);
  });
  test('Old medicine retains its original time',(){
    expect(doseTimes(base),[480]);
  });
  test('Walking estimate uses height and weight',(){
    expect(estimatedDistanceKm(8000,170),closeTo(5.644,0.001));
    expect(estimatedWalkingCalories(8000,170,70),closeTo(197.54,0.01));
    expect(estimatedWalkingCalories(8000,null,70),isNull);
  });
}
