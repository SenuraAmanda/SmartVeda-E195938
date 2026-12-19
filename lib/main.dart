import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'auth_page.dart';
import 'home.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try { await restoreTheme(); } catch (_) { /* Use system appearance if local storage fails. */ }
  if (supabaseUrl.startsWith('YOUR_') || supabaseKey.startsWith('YOUR_')) {
    runApp(const SetupApp('Add your Supabase URL and publishable key in lib/config.dart.'));
    return;
  }
  try {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
    runApp(const SmartVeda());
  } catch (_) {
    runApp(const SetupApp('Could not initialize the database. Check your URL, public key and internet connection.'));
  }
}
class SetupApp extends StatelessWidget {
  final String problem;
  const SetupApp(this.problem,{super.key});
  @override Widget build(BuildContext context) => MaterialApp(theme:appTheme(),darkTheme:appTheme(brightness: Brightness.dark),themeMode:appThemeMode.value,debugShowCheckedModeBanner:false,home:Scaffold(body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(problem,textAlign:TextAlign.center)))));
}
class SmartVeda extends StatelessWidget {
  const SmartVeda({super.key});
  @override Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appThemeMode,
    builder: (context, mode, _) => MaterialApp(
      title: 'SmartVeda', debugShowCheckedModeBanner: false,
      theme: appTheme(), darkTheme: appTheme(brightness: Brightness.dark),
      themeMode: mode, home: const AuthGate(),
    ),
  );
}
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override State<AuthGate> createState()=>_AuthGateState();
}
class _AuthGateState extends State<AuthGate> {
  final auth = Supabase.instance.client.auth;
  StreamSubscription<AuthState>? subscription;
  bool recovery = false;
  @override void initState(){
    super.initState();
    subscription = auth.onAuthStateChange.listen((event){if(mounted) setState((){});},onError:(Object error){if(mounted) message(context,'Session update failed. Check your connection.');});
  }
  @override void dispose(){subscription?.cancel();super.dispose();}
  @override Widget build(BuildContext context){
    final user=auth.currentUser;
    if(user!=null && !recovery) return HomePage(key: ValueKey(user.id), user: user);
    return AuthPage(onRecovery:(value){if(mounted) setState(()=>recovery=value);});
  }
}
