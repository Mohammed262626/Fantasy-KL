import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/app_strings.dart';
import '../contact.dart';
import '../models.dart';
import '../providers.dart';
import '../settings.dart';
import '../theme.dart';
import '../widgets.dart';

/// Sign in / create account. Register also collects the club (team) name and
/// stores it in the auth user metadata until the profile tables land in step 2.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _teamName = TextEditingController();

  bool _register = false;
  bool _obscure = true;
  bool _loading = false;
  bool _remember = true;
  String? _batch;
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

  String _friendly(AppStrings s, String raw) {
    final m = raw.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return s.t('Wrong email or password.');
    }
    if (m.contains('already registered')) {
      return s.t('This email already has an account. Sign in instead.');
    }
    if (m.contains('not confirmed') || m.contains('unconfirmed')) {
      return s.t('Please confirm your email, then sign in.');
    }
    if (m.contains('rate limit') || m.contains('too many')) {
      return s.t('Too many attempts. Wait a minute and try again.');
    }
    if (m.contains('password')) {
      return s.t('Password must be at least 6 characters.');
    }
    // Never surface the raw auth error to the user.
    return s.t('Something went wrong. Check your connection.');
  }

  Future<void> _saveRemember() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kUniRememberSessionKey, _remember);
    } catch (_) {}
  }

  Future<void> _forgot() async {
    final s = AppStrings.of(context);
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error =
          s.t('Enter your email first, then tap "Forgot password".'));
      return;
    }

    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      // Sends a reset link that opens the web app's change-password screen.
      // The call reports success whether or not the address has an account, so
      // it never reveals which e-mails are registered.
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: kUniRecoveryRedirect,
      );
    } catch (_) {
      // Ignored on purpose — see above.
    }
    if (!mounted) return;
    setState(() => _loading = false);
    await _showResetSent(email);
  }

  /// Confirms the reset e-mail and offers the WhatsApp fallback for managers
  /// who would rather have the admins issue a temporary password.
  Future<void> _showResetSent(String email) async {
    final s = AppStrings.of(context);
    final toWhatsApp = await showUniSheet<bool>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.t('Check your email'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.resetLinkSent(email), style: Uni.body(12, color: Uni.dim)),
            const SizedBox(height: 10),
            Text(
              s.t('Open the link and set a new password. The link expires in one hour — check your spam folder if you do not see it.'),
              style: Uni.body(11, color: Uni.faint),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.t('Message on WhatsApp')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.t('OK')),
          ),
        ],
      ),
    );
    if (toWhatsApp != true || !mounted) return;

    final message =
        '${s.t('Hello, I forgot my password and need help signing in.')}\n$email';
    try {
      await ref.read(uniUrlOpenerProvider)(uniWhatsAppUri(text: message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = s.t(
            'Could not open WhatsApp. Contact the admins on 00249967827496.'));
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_register && _batch == null) {
      setState(() => _error = AppStrings.of(context).t('Please choose your batch.'));
      return;
    }
    FocusScope.of(context).unfocus();
    final s = AppStrings.of(context);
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
          data: {
            'team_name': team,
            'display_name': team,
            'batch': _batch,
          },
        );
        await _saveRemember();
        if (!mounted) return;
        if (res.session == null) {
          setState(() {
            _error = s.t('Account created. Check your email to confirm, then sign in.');
            _register = false;
          });
        } else {
          context.go('/');
        }
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = _friendly(s, e.message));
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = s.t('Something went wrong. Check your connection.'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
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
                  const KamsaLogo(width: 156),
                  const SizedBox(height: 16),
                  Text(
                    _isLogin ? s.t('Welcome back') : s.t('Build your club'),
                    style: Uni.title(24),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _isLogin
                        ? s.t('Sign in to manage your squad.')
                        : s.t('One account, one team, one shot at the title.'),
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
                              decoration: InputDecoration(
                                labelText: s.t('Team name'),
                                hintText: s.t('e.g. Faculty FC'),
                                prefixIcon:
                                    const Icon(Icons.shield_outlined, size: 19),
                                counterText: '',
                              ),
                              validator: (v) {
                                final val = (v ?? '').trim();
                                if (val.length < 3) {
                                  return s.t('Use at least 3 characters.');
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _batch,
                              isExpanded: true,
                              style: Uni.body(14),
                              icon: Icon(Icons.expand_more_rounded,
                                  size: 20, color: Uni.dim),
                              decoration: InputDecoration(
                                labelText: s.t('Your batch'),
                                prefixIcon:
                                    const Icon(Icons.groups_outlined, size: 19),
                              ),
                              hint: Text(s.t('Select your batch'),
                                  style: Uni.body(14, color: Uni.faint)),
                              dropdownColor: Uni.surface2,
                              items: [
                                for (final b in kUniBatches)
                                  DropdownMenuItem(
                                    value: b,
                                    child: Text(s.batch(b)),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _batch = v),
                              validator: (v) =>
                                  v == null ? s.t('Please choose your batch.') : null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            style: Uni.body(14),
                            decoration: InputDecoration(
                              labelText: s.t('Email'),
                              hintText: s.t('you@university.edu'),
                              prefixIcon:
                                  const Icon(Icons.alternate_email, size: 19),
                            ),
                            validator: (v) {
                              final val = (v ?? '').trim();
                              if (!val.contains('@') || !val.contains('.')) {
                                return s.t('Enter a valid email.');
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
                              labelText: s.t('Password'),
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
                                return s.t('At least 6 characters.');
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
                                child: Text(s.t('Forgot password?'),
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
                                Uni.accent.withValues(alpha: 0.35),
                            activeThumbColor: Uni.accent,
                            title: Text(s.t('Keep me signed in'),
                                style: Uni.body(12.5)),
                            subtitle: Text(
                              _remember
                                  ? s.t('You will not need to sign in again on this device.')
                                  : s.t('You will sign in again next time the app opens.'),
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
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Uni.onAccent,
                                      ),
                                    )
                                  : Text(_isLogin
                                      ? s.t('Sign in')
                                      : s.t('Create account')),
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
                        _isLogin ? s.t('New here?') : s.t('Already registered?'),
                        style: Uni.body(12, color: Uni.dim),
                      ),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => setState(() {
                                  _register = !_register;
                                  _error = null;
                                }),
                        child: Text(_isLogin
                            ? s.t('Create account')
                            : s.t('Sign in')),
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
    final s = AppStrings.of(context);
    Widget tab(String label, bool active, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: Uni.motion(context, 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? Uni.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: Uni.title(12.5,
                  color: active ? Uni.onAccent : Uni.dim),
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
          tab(s.t('Sign in'), _isLogin, () {
            if (_register) setState(() => _register = false);
          }),
          tab(s.t('Register'), _register, () {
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
        color: Uni.warn.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Uni.warn.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 16, color: Uni.warn),
          const SizedBox(width: 7),
          Expanded(child: Text(text, style: Uni.body(11.5, color: Uni.warn))),
        ],
      ),
    );
  }
}