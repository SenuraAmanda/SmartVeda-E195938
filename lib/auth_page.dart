import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'ui.dart';

class AuthPage extends StatefulWidget {
  final ValueChanged<bool> onRecovery;

  const AuthPage({
    super.key,
    required this.onRecovery,
  });

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final auth = Supabase.instance.client.auth;

  final email = TextEditingController();
  final name = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  final otp = TextEditingController();

  String mode = 'login';

  bool busy = false;
  bool hidden = true;
  bool verifiedRecovery = false;

  @override
  void dispose() {
    email.dispose();
    name.dispose();
    password.dispose();
    confirm.dispose();
    otp.dispose();
    super.dispose();
  }

  void change(String next) {
    setState(() {
      mode = next;
      password.clear();
      confirm.clear();
      otp.clear();
    });
  }

  bool validEmail(String address) {
    return RegExp(
      r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
    ).hasMatch(address);
  }

  // Display understandable error messages
  String friendlyError(AuthException e) {
    final text = e.message.toLowerCase();

    if (text.contains('error sending') ||
        text.contains('unexpected_failure')) {
      return 'Could not send email. Check Supabase SMTP settings and Auth logs.';
    }

    if (text.contains('rate limit') ||
        text.contains('security purposes')) {
      return 'Too many requests. Please try again later.';
    }

    if (text.contains('expired') ||
        text.contains('token not found')) {
      return 'Invalid or expired code. Request a new code.';
    }

    return e.message;
  }

  // Login, registration and OTP verification
  Future<void> submit() async {
    final address = email.text.trim();

    if (!validEmail(address)) {
      message(context, 'Enter a valid email address.');
      return;
    }

    if (mode == 'register' || mode == 'newPassword') {
      if (password.text.length < 8) {
        message(context, 'Password must contain at least 8 characters.');
        return;
      }

      if (password.text != confirm.text) {
        message(context, 'Passwords do not match.');
        return;
      }
    }

    if (mode == 'register') {
      if (name.text.trim().isEmpty ||
          name.text.trim().length > 100) {
        message(context, 'Enter your full name.');
        return;
      }
    }

    if (mode == 'verify' || mode == 'recoveryCode') {
      if (!RegExp(r'^\d{6,10}$').hasMatch(otp.text.trim())) {
        message(context, 'Enter the code from your email.');
        return;
      }
    }

    if (mode == 'login' && password.text.isEmpty) {
      message(context, 'Enter your password.');
      return;
    }

    setState(() {
      busy = true;
    });

    try {

      // LOGIN
      if (mode == 'login') {
        await auth.signInWithPassword(
          email: address,
          password: password.text,
        );
      }

      // CREATE ACCOUNT
      else if (mode == 'register') {
        final result = await auth.signUp(
          email: address,
          password: password.text,
          data: {
            'full_name': name.text.trim(),
          },
        );

        if (mounted && result.session == null) {
          change('verify');

          message(
            context,
            'Check your email for the verification code.',
          );
        }
      }

      // VERIFY ACCOUNT OTP
      else if (mode == 'verify') {
        await auth.verifyOTP(
          email: address,
          token: otp.text.trim(),
          type: OtpType.email,
        );
      }

      // SEND PASSWORD RESET OTP
      else if (mode == 'forgot') {
        await auth.resetPasswordForEmail(address);

        if (mounted) {
          change('recoveryCode');

          message(
            context,
            'If the account exists, check your email for a code.',
          );
        }
      }

      // VERIFY PASSWORD RESET OTP
      else if (mode == 'recoveryCode') {
        widget.onRecovery(true);

        try {
          final result = await auth.verifyOTP(
            email: address,
            token: otp.text.trim(),
            type: OtpType.recovery,
          );

          if (result.session == null) {
            throw StateError('No recovery session');
          }

          verifiedRecovery = true;

          if (mounted) {
            change('newPassword');
          }
        } catch (_) {
          widget.onRecovery(false);
          rethrow;
        }
      }

      // UPDATE PASSWORD
      else if (mode == 'newPassword' && verifiedRecovery) {
        await auth.updateUser(
          UserAttributes(
            password: password.text,
          ),
        );

        await auth.signOut();

        if (mounted) {
          verifiedRecovery = false;
          widget.onRecovery(false);

          change('login');

          message(
            context,
            'Password changed. Sign in with your new password.',
          );
        }
      }

    } on AuthException catch (e) {
      if (mounted) {
        message(context, friendlyError(e));
      }
    } catch (_) {
      if (mounted) {
        message(
          context,
          'Request failed. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  // RESEND OTP CODE
  Future<void> resend() async {
    setState(() {
      busy = true;
    });

    try {
      if (mode == 'verify') {
        await auth.resend(
          type: OtpType.signup,
          email: email.text.trim(),
        );
      } else {
        await auth.resetPasswordForEmail(
          email.text.trim(),
        );
      }

      if (mounted) {
        message(
          context,
          'If available, a new code has been sent.',
        );
      }

    } on AuthException catch (e) {
      if (mounted) {
        message(context, friendlyError(e));
      }
    } catch (_) {
      if (mounted) {
        message(context, 'Could not send code.');
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  // RETURN TO LOGIN
  Future<void> backToLogin() async {
    if (verifiedRecovery) {
      setState(() {
        busy = true;
      });

      try {
        await auth.signOut();

        verifiedRecovery = false;
        widget.onRecovery(false);

      } catch (_) {
        if (mounted) {
          message(
            context,
            'Could not close recovery session. Try again.',
          );
        }
        return;

      } finally {
        if (mounted) {
          setState(() {
            busy = false;
          });
        }
      }
    }

    if (mounted) {
      change('login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = {
      'login': 'Welcome back',
      'register': 'Create your account',
      'verify': 'Verify your email',
      'forgot': 'Forgot password?',
      'recoveryCode': 'Enter reset code',
      'newPassword': 'Choose a new password',
    };

    final buttons = {
      'login': 'Sign in',
      'register': 'Create account',
      'verify': 'Verify email',
      'forgot': 'Send reset code',
      'recoveryCode': 'Verify code',
      'newPassword': 'Reset password',
    };

    final showPassword =
        mode == 'login' ||
            mode == 'register' ||
            mode == 'newPassword';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),

            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 460,
              ),

              child: Column(
                crossAxisAlignment:
                CrossAxisAlignment.stretch,

                children: [

                  // APPLICATION LOGO
                  Container(
                    alignment: Alignment.centerLeft,

                    child: const CircleAvatar(
                      radius: 32,
                      backgroundColor: Color(0xFFD8EFE4),

                      child: Icon(
                        Icons.monitor_heart_outlined,
                        size: 34,
                        color: green,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    'SmartVeda',
                    style: TextStyle(
                      color: green,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 22),

                  // PAGE TITLE
                  SectionTitle(
                    titles[mode]!,

                    mode == 'recoveryCode' ||
                        mode == 'verify'
                        ? 'Use the one-time code sent to your email.'
                        : 'Your personal health companion.',
                  ),

                  const SizedBox(height: 24),

                  // FULL NAME
                  if (mode == 'register') ...[
                    TextField(
                      controller: name,
                      enabled: !busy,
                      maxLength: 100,
                      textCapitalization:
                      TextCapitalization.words,

                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        prefixIcon: Icon(
                          Icons.person_outline,
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),
                  ],

                  // EMAIL ADDRESS
                  TextField(
                    controller: email,

                    enabled: !busy &&
                        ![
                          'verify',
                          'recoveryCode',
                          'newPassword',
                        ].contains(mode),

                    keyboardType:
                    TextInputType.emailAddress,

                    autocorrect: false,

                    decoration: const InputDecoration(
                      labelText: 'Email address',

                      prefixIcon: Icon(
                        Icons.email_outlined,
                      ),
                    ),
                  ),

                  // PASSWORD
                  if (showPassword) ...[
                    const SizedBox(height: 14),

                    TextField(
                      controller: password,
                      enabled: !busy,
                      obscureText: hidden,
                      autocorrect: false,
                      enableSuggestions: false,

                      decoration: InputDecoration(
                        labelText: 'Password',

                        prefixIcon: const Icon(
                          Icons.lock_outline,
                        ),

                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              hidden = !hidden;
                            });
                          },

                          icon: Icon(
                            hidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                  ],

                  // CONFIRM PASSWORD
                  if (mode == 'register' ||
                      mode == 'newPassword') ...[
                    const SizedBox(height: 14),

                    TextField(
                      controller: confirm,
                      enabled: !busy,
                      obscureText: true,

                      decoration: const InputDecoration(
                        labelText: 'Confirm password',

                        prefixIcon: Icon(
                          Icons.lock_outline,
                        ),
                      ),
                    ),
                  ],

                  // EMAIL OTP CODE
                  if (mode == 'verify' ||
                      mode == 'recoveryCode') ...[
                    const SizedBox(height: 14),

                    TextField(
                      controller: otp,
                      enabled: !busy,
                      keyboardType: TextInputType.number,

                      autofillHints: const [
                        AutofillHints.oneTimeCode,
                      ],

                      decoration: const InputDecoration(
                        labelText: 'Email code',

                        prefixIcon: Icon(
                          Icons.pin_outlined,
                        ),
                      ),
                    ),
                  ],

                  // FORGOT PASSWORD BUTTON
                  if (mode == 'login')
                    Align(
                      alignment: Alignment.centerRight,

                      child: TextButton(
                        onPressed: busy
                            ? null
                            : () {
                          change('forgot');
                        },

                        child: const Text(
                          'Forgot password?',
                        ),
                      ),
                    ),

                  const SizedBox(height: 14),

                  // MAIN BUTTON
                  FilledButton(
                    onPressed: busy ? null : submit,

                    child: busy
                        ? const SizedBox(
                      width: 22,
                      height: 22,

                      child:
                      CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                        : Text(buttons[mode]!),
                  ),

                  // RESEND CODE BUTTON
                  if (mode == 'verify' ||
                      mode == 'recoveryCode')
                    TextButton(
                      onPressed: busy ? null : resend,

                      child: const Text(
                        'Resend email code',
                      ),
                    ),

                  // REGISTER OR RETURN TO LOGIN
                  TextButton(
                    onPressed: busy
                        ? null
                        : mode == 'login'
                        ? () {
                      change('register');
                    }
                        : backToLogin,

                    child: Text(
                      mode == 'login'
                          ? 'New here? Create account'
                          : 'Back to sign in',
                    ),
                  ),

                  const SizedBox(height: 12),

                  const Text(
                    'Your health records are linked to your account.',

                    textAlign: TextAlign.center,

                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}