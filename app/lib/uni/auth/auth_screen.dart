import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../settings.dart';
import '../theme.dart';
import '../widgets.dart';

/// Sign in / create account. Register also collects the club (team) name and
/// stores it in the auth user metadata until the profile tables land in step 2.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _teamName = TextEditingController();

  bool _register = false;
  bool _obscure = true;
  bool _loading = false;
  bool _remember = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    readRememberSession().then((value) {
      if (mounted) setState(() => _remember = value);
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _teamName.dispose();
    super.dispose();
  }

  bool get _isLogin => !_register;

  String _friendly(String raw) {
    final m = raw.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return 'Wrong email or password.';
    }
    if (m.contains('already registered')) {
      return 'This email already has an account. Sign in instead.';
    }
    if (m.contains('not confirmed') || m.contains('unconfirmed')) {
      return 'Please confirm your email, then sign in.';
    }
    if (m.contains('rate limit') || m.contains('too many')) {
      return 'Too many attempts. Wait a minute and try again.';
    }
    if (m.contains('password')) return 'Password must be at least 6 characters.';
    return raw;
  }

  Future<void> _saveRemember() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kUniRememberSessionKey, _remember);
    } catch (_) {}
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Enter your email first, then tap "Forgot password".');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('A password reset link was sent to $email.'),
          duration: const Duration(seconds: 4),
        ),
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = _friendly(e.message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not send the reset email. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    final db = Supabase.instance.client;
    try {
      if (_isLogin) {
        await db.auth.signInWithPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
        await _saveRemember();
        if (mounted) context.go('/');
      } else {
        final team = _teamName.text.trim();
        final res = await db.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'team_name': team, 'display_name': team},
        );
        await _saveRemember();
        if (!mounted) return;
        if (res.session == null) {
          setState(() {
            _error = 'Account created. Check your email to confirm, then sign in.';
            _register = false;
          });
        } else {
          context.go('/');
        }
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = _friendly(e.message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Uni.bg,
      body: PitchBackdrop(
        opacity: 0.55,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 32),
              child: Column(
                children: [
                  const UniLogo(size: 64),
                  const SizedBox(height: 16),
                  Text(
                    _isLogin ? 'Welcome back' : 'Build your club',
                    style: Uni.title(24),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _isLogin
                        ? 'Sign in to manage your squad.'
                        : 'One account, one team, one shot at the title.',
                    textAlign: TextAlign.center,
                    style: Uni.body(12, color: Uni.dim),
                  ),
                  const SizedBox(height: 22),
                  _modeSwitch(),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                    decoration: Uni.card(),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          if (_register) ...[
                            TextFormField(
                              controller: _teamName,
                              textInputAction: TextInputAction.next,
                              style: Uni.body(14),
                              maxLength: 30,
                              decoration: const InputDecoration(
                                labelText: 'Team name',
                                hintText: 'e.g. Faculty FC',
                                prefixIcon: Icon(Icons.shield_outlined, size: 19),
                                counterText: '',
                              ),
                              validator: (v) {
                                final s = (v ?? '').trim();
                                if (s.length < 3) return 'Use at least 3 characters.';
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            style: Uni.body(14),
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              hintText: 'you@university.edu',
                              prefixIcon: Icon(Icons.alternate_email, size: 19),
                            ),
                            validator: (v) {
                              final s = (v ?? '').trim();
                              if (!s.contains('@') || !s.contains('.')) {
                                return 'Enter a valid email.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            style: Uni.body(14),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline, size: 19),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscure ? Icons.visibility_off : Icons.visibility,
                                  size: 19,
                                  color: Uni.faint,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (v) {
                              if ((v ?? '').length < 6) {
                                return 'At least 6 characters.';
                              }
                              return null;
                            },
                          ),
                          if (_isLogin)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _loading ? null : _forgot,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 0),
                                  minimumSize: const Size(0, 30),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text('Forgot password?',
                                    style: Uni.body(11, color: Uni.dim)),
                              ),
                            ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: _remember,
                            onChanged: _loading
                                ? null
                                : (v) => setState(() => _remember = v),
                            activeTrackColor:
                                Uni.lime.withValues(alpha: 0.35),
                            activeThumbColor: Uni.lime,
                            title: Text('Keep me signed in',
                                style: Uni.body(12.5)),
                            subtitle: Text(
                              _remember
                                  ? 'You will not need to sign in again on this device.'
                                  : 'You will sign in again next time the app opens.',
                              style: Uni.body(9.5, color: Uni.faint),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            _errorBox(_error!),
                          ],
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _loading ? null : _submit,
                              child: _loading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF10170D),
                                      ),
                                    )
                                  : Text(_isLogin ? 'Sign in' : 'Create account'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isLogin ? 'New here?' : 'Already registered?',
                        style: Uni.body(12, color: Uni.dim),
                      ),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => setState(() {
                                  _register = !_register;
                                  _error = null;
                                }),
                        child: Text(_isLogin ? 'Create account' : 'Sign in'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeSwitch() {
    Widget tab(String label, bool active, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? Uni.lime : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: Uni.title(12.5,
                  color: active ? const Color(0xFF10170D) : Uni.dim),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Uni.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Uni.line),
      ),
      child: Row(
        children: [
          tab('Sign in', _isLogin, () {
            if (_register) setState(() => _register = false);
          }),
          tab('Register', _register, () {
            if (!_register) setState(() => _register = true);
          }),
        ],
      ),
    );
  }

  Widget _errorBox(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Uni.red.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Uni.red.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 16, color: Uni.red),
          const SizedBox(width: 7),
          Expanded(child: Text(text, style: Uni.body(11.5, color: Uni.red))),
        ],
      ),
    );
  }
}