import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/app_strings.dart';
import '../providers.dart';
import '../settings.dart';
import '../theme.dart';
import '../widgets.dart';

/// Forced after an admin issues a one-time temporary password: the manager must
/// set a new password before the app opens anything else. The router keeps every
/// other route pointing here until the change goes through.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _saving = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String _friendly(AppStrings s, String raw) {
    final m = raw.toLowerCase();
    if (m.contains('password')) return s.t('At least 6 characters.');
    if (m.contains('rate limit') || m.contains('too many')) {
      return s.t('Too many attempts. Wait a minute and try again.');
    }
    return s.t('Could not change the password. Check your connection.');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final s = AppStrings.of(context);
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await ref.read(uniPasswordChangerProvider)(_password.text);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showUniToast(context, _friendly(s, e.message), error: true);
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showUniToast(
        context,
        s.t('Could not change the password. Check your connection.'),
        error: true,
      );
      return;
    }

    // The reset is finished — let the router move on.
    uniRecoveryPending = false;
    ref.invalidate(uniPasswordResetPendingProvider);
    if (!mounted) return;
    setState(() => _saving = false);
    showUniToast(context, s.t('Password changed. Welcome back.'));
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return Scaffold(
      backgroundColor: Uni.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 32),
            child: Column(
              children: [
                const KamsaLogo(width: 132),
                const SizedBox(height: 16),
                Text(s.t('Choose a new password'), style: Uni.title(22)),
                const SizedBox(height: 6),
                Text(
                  uniRecoveryPending
                      ? s.t('Set a new password for your account to continue.')
                      : s.t('The admins gave you a temporary password. Set your own to continue.'),
                  textAlign: TextAlign.center,
                  style: Uni.body(11.5, color: Uni.dim),
                ),
                const SizedBox(height: 20),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        autofocus: true,
                        style: Uni.body(12.5),
                        decoration: InputDecoration(
                          labelText: s.t('New password'),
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
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirm,
                        obscureText: _obscure,
                        style: Uni.body(12.5),
                        decoration: InputDecoration(
                          labelText: s.t('Confirm new password'),
                          prefixIcon: const Icon(Icons.lock_outline, size: 19),
                        ),
                        validator: (v) {
                          if (v != _password.text) {
                            return s.t('The passwords do not match.');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _save,
                          child: _saving
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Uni.onAccent),
                                )
                              : Text(s.t('Save password')),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
