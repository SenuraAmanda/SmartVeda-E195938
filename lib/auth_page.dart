import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'ui.dart';

class AuthPage extends StatefulWidget {
  final ValueChanged<bool> onRecovery;
  const AuthPage({super.key,required this.onRecovery});
  @override State<AuthPage> createState()=>_AuthPageState();
}
class _AuthPageState extends State<AuthPage> {
  final auth=Supabase.instance.client.auth;
  final email=TextEditingController(), name=TextEditingController(), password=TextEditingController(), otp=TextEditingController(), confirm=TextEditingController();
  String mode='login';
  bool busy=false, hidden=true, verifiedRecovery=false;
  @override void dispose(){email.dispose();name.dispose();password.dispose();otp.dispose();confirm.dispose();super.dispose();}
  void change(String next){setState((){mode=next;password.clear();confirm.clear();otp.clear();});}
  String friendlyError(AuthException e) {
    final text = e.message.toLowerCase();
    if (text.contains('error sending') || text.contains('unexpected_failure')) {
      return 'Could not send email. Check Supabase SMTP settings and Auth logs.';
    }
    if (text.contains('rate limit') || text.contains('security purposes')) {
      return 'Too many requests. Please try again later.';
    }
    if (text.contains('expired') || text.contains('token not found')) {
      return 'Invalid or expired code. Request a new code.';
    }
    return e.message;
  }
  bool validEmail(String e)=>RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(e);
  Future<void> submit() async {
    final address=email.text.trim();
    if(!validEmail(address)){message(context,'Enter a valid email address.');return;}
    if((mode=='register'||mode=='newPassword')&&(password.text.length<8||password.text!=confirm.text)){message(context,'Use at least 8 characters and matching passwords.');return;}
    if(mode=='register'&&(name.text.trim().isEmpty||name.text.trim().length>100)){message(context,'Enter your name (1–100 characters).');return;}
    if((mode=='verify'||mode=='recoveryCode')&&!RegExp(r'^\d{6,10}$').hasMatch(otp.text.trim())){message(context,'Enter the code from your email.');return;}
    if(mode=='login'&&password.text.isEmpty){message(context,'Enter your password.');return;}
    setState(()=>busy=true);
    try {
      if(mode=='login') {
        await auth.signInWithPassword(email:address,password:password.text);
      } else if(mode=='register') {
        final result=await auth.signUp(email:address,password:password.text,data:{'full_name':name.text.trim()});
        if(mounted && result.session==null){change('verify');message(context,'Check your email for the confirmation code.');}
      } else if(mode=='verify') {
        await auth.verifyOTP(email:address,token:otp.text.trim(),type:OtpType.email);
      } else if(mode=='forgot') {
        await auth.resetPasswordForEmail(address);
        if(mounted){change('recoveryCode');message(context,'If the account exists, check your email for a code.');}
      } else if(mode=='recoveryCode') {
        widget.onRecovery(true);
        try {
          final result=await auth.verifyOTP(email:address,token:otp.text.trim(),type:OtpType.recovery);
          if(result.session==null) throw StateError('No recovery session');
          verifiedRecovery=true;
          if(mounted) change('newPassword');
        } catch (_) {widget.onRecovery(false);rethrow;}
      } else if(mode=='newPassword' && verifiedRecovery) {
        await auth.updateUser(UserAttributes(password:password.text));
        await auth.signOut();
        if(mounted){verifiedRecovery=false;widget.onRecovery(false);change('login');message(context,'Password changed. Sign in with your new password.');}
      }
    } on AuthException catch(e){if(mounted) message(context,friendlyError(e));}
    catch(_){if(mounted) message(context,'Request failed. Check your connection and try again.');}
    finally{if(mounted) setState(()=>busy=false);}
  }
  Future<void> resend() async {
    setState(()=>busy=true);
    try {
      if(mode=='verify') {await auth.resend(type:OtpType.signup,email:email.text.trim());}
      else {await auth.resetPasswordForEmail(email.text.trim());}
      if(mounted) message(context,'If available, a new code has been sent.');
    } on AuthException catch(e){if(mounted) message(context,friendlyError(e));}
    catch(_){if(mounted) message(context,'Could not send code.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> backToLogin() async {
    if(verifiedRecovery){
      setState(()=>busy=true);
      try {await auth.signOut();verifiedRecovery=false;widget.onRecovery(false);}
      catch(_){if(mounted)message(context,'Could not close recovery session. Try again.');return;}
      finally{if(mounted)setState(()=>busy=false);}
    }
    if(mounted)change('login');
  }
  @override Widget build(BuildContext context){
    final titles={'login':'Welcome back','register':'Create your account','verify':'Verify your email','forgot':'Forgot password?','recoveryCode':'Enter reset code','newPassword':'Choose a new password'};
    final buttons={'login':'Sign in','register':'Create account','verify':'Verify email','forgot':'Send reset code','recoveryCode':'Verify code','newPassword':'Reset password'};
    final showPassword=mode=='login'||mode=='register'||mode=='newPassword';
    return Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:460),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(alignment:Alignment.centerLeft,child:const SmartVedaLogo(size:64)),
      const SizedBox(height:16),Text('SmartVeda',style:TextStyle(color:Theme.of(context).colorScheme.primary,fontSize:24,fontWeight:FontWeight.w800)),
      const SizedBox(height:22),SectionTitle(titles[mode]!,mode=='recoveryCode'||mode=='verify'?'Use the one-time code sent to your email.':'Your personal health companion.'),
      const SizedBox(height:24),
      if(mode=='register')... [TextField(controller:name,enabled:!busy,maxLength:100,textCapitalization:TextCapitalization.words,decoration:const InputDecoration(labelText:'Full name',prefixIcon:Icon(Icons.person_outline))),const SizedBox(height:12)],
      TextField(controller:email,enabled:!busy&&!['verify','recoveryCode','newPassword'].contains(mode),keyboardType:TextInputType.emailAddress,autocorrect:false,decoration:const InputDecoration(labelText:'Email address',prefixIcon:Icon(Icons.email_outlined))),
      if(showPassword)...[const SizedBox(height:14),TextField(controller:password,enabled:!busy,obscureText:hidden,autocorrect:false,enableSuggestions:false,decoration:InputDecoration(labelText:'Password',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:IconButton(onPressed:()=>setState(()=>hidden=!hidden),icon:Icon(hidden?Icons.visibility_outlined:Icons.visibility_off_outlined))))],
      if(mode=='register'||mode=='newPassword')...[const SizedBox(height:14),TextField(controller:confirm,enabled:!busy,obscureText:true,decoration:const InputDecoration(labelText:'Confirm password',prefixIcon:Icon(Icons.lock_outline)))],
      if(mode=='verify'||mode=='recoveryCode')...[const SizedBox(height:14),TextField(controller:otp,enabled:!busy,keyboardType:TextInputType.number,autofillHints:const [AutofillHints.oneTimeCode],decoration:const InputDecoration(labelText:'Email code',prefixIcon:Icon(Icons.pin_outlined)))],
      if(mode=='login')Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy?null:()=>change('forgot'),child:const Text('Forgot password?'))),
      const SizedBox(height:14),FilledButton(onPressed:busy?null:submit,child:busy?const SizedBox(width:22,height:22,child:CircularProgressIndicator(strokeWidth:2)):Text(buttons[mode]!)),
      if(mode=='verify'||mode=='recoveryCode')TextButton(onPressed:busy?null:resend,child:const Text('Resend email code')),
      TextButton(onPressed:busy?null:mode=='login'?()=>change('register'):backToLogin,child:Text(mode=='login'?'New here? Create account':'Back to sign in')),
      const SizedBox(height:12),Text('Your health records are linked to your account.',textAlign:TextAlign.center,style:TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
      TextButton.icon(onPressed:()=>openAppearance(context),icon:const Icon(Icons.brightness_6_outlined),label:const Text('Appearance')),
    ]))))));
  }
}
