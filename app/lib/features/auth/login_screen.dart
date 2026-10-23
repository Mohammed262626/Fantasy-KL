import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';

/// تسجيل الدخول وربط الدفعة — KaMSA Auth (design/15-auth) — 1:1 rebuild.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _batch;
  final _teamName = TextEditingController();

  bool _obscure = true;
  bool _loading = false;
  bool _signUpMode = false; // opens on تسجيل الدخول; sign-up is one tap away
  bool _remember = true; // keep me signed in on this device

  static const _batches = ['29', '30', '31', '32', '33', '34', '35', 'كادر'];

  @override
  void initState() {
    super.initState();
    _restoreRemembered();
  }

  /// Prefill the last email when "تذكرني" was left enabled.
  Future<void> _restoreRemembered() async {
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool('remember_login') ?? true;
    final saved = prefs.getString('login_email');
    if (!mounted) return;
    setState(() {
      _remember = remember;
      if (remember && saved != null && saved.isNotEmpty) _email.text = saved;
    });
  }

  Future<void> _persistRemember() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('remember_login', _remember);
    if (_remember) {
      await prefs.setString('login_email', _email.text.trim());
    } else {
      await prefs.remove('login_email');
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _teamName.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      duration: const Duration(seconds: 5),
    ));
  }

  /// Map Supabase's English errors to plain Arabic.
  String _friendlyAuthError(String raw) {
    final m = raw.toLowerCase();
    if (m.contains('invalid login credentials')) return 'البريد الإلكتروني أو كلمة المرور غير صحيحة';
    if (m.contains('not confirmed') || m.contains('unconfirmed')) {
      return 'فعّل بريدك الإلكتروني أولاً (رابط التأكيد) ثم سجّل الدخول';
    }
    if (m.contains('already registered')) return 'هذا البريد مسجّل بالفعل — استخدم تسجيل الدخول';
    if (m.contains('rate limit') || m.contains('too many')) return 'محاولات كثيرة — انتظر دقيقة ثم حاول';
    return raw;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final db = Supabase.instance.client;
    try {
      await _persistRemember();
      final res = await db.auth.signUp(
        email: _email.text.trim(),
        password: _password.text,
        data: {
          'display_name': _teamName.text.trim(),
          'batch': _batch ?? '',
          'team_name': _teamName.text.trim(),
        },
      );
      // handle_new_user trigger creates the profile server-side.
      if (res.session != null && _teamName.text.trim().isNotEmpty && mounted) {
        try {
          await db.rpc('create_my_entry', params: {'p_name': _teamName.text.trim()});
        } catch (_) {
          // entry might already exist — non-fatal
        }
      }
      if (res.session == null && mounted) {
        _toast('تم إنشاء الحساب! فعّل البريد الإلكتروني (رابط التأكيد) ثم سجّل الدخول');
      }
    } on AuthException catch (e) {
      if (mounted) _toast(_friendlyAuthError(e.message));
    } catch (_) {
      if (mounted) _toast('حدث خطأ غير متوقع — تأكد من الاتصال وحاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await _persistRemember();
      // Success: router's auth listener navigates home automatically.
      await Supabase.instance.client.auth
          .signInWithPassword(email: _email.text.trim(), password: _password.text);
    } on AuthException catch (e) {
      if (mounted) _toast(_friendlyAuthError(e.message));
    } catch (_) {
      if (mounted) _toast('حدث خطأ غير متوقع — تأكد من الاتصال وحاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---------- design tokens (15-auth) ----------

  static const _cLowest = Color(0xFF000e26); // surface-container-lowest
  static const _cHigh = Color(0xFF1c2a43); // surface-container-high
  static const _fSecondary = Color(0xFFa2c9ff); // text-secondary
  static const _fVariant = Color(0xFFbbc9cc); // on-surface-variant
  static const _fOutline = Color(0xFF869396); // outline (icons, dim text)
  static const _onPrimaryContainer = Color(0xFF004650);

  InputDecoration _fieldStyle(IconData leadingIcon, Widget? suffix) {
    return InputDecoration(
      filled: true,
      fillColor: _cLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      prefixIcon: Icon(leadingIcon, size: 20, color: _fOutline),
      suffixIcon: suffix,
      hintStyle: const TextStyle(color: _fOutline, fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: K.cyan, width: 1),
      ),
    );
  }

  Widget _label(String text, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: K.cyan),
        const SizedBox(width: 5),
        Expanded(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _fVariant, fontSize: 12.5, fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final headline = GoogleFonts.spaceGrotesk();
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: K.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            // content — vertically balanced like the design; scrolls without overflow when short
            CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                  // logo block — plain mark, no card/glow
                  Center(
                    child: Column(
                      children: [
                        SizedBox(
                          width: 132,
                          height: 108,
                          child: Image.asset('assets/branding/kamsa_logo_dark.png',
                              fit: BoxFit.contain),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.medical_services, size: 18, color: K.gold),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text('KAMSA FANTASY PREMIER LEAGUE',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: K.gold, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('فانتزي دوري طلاب طب جامعة كسلا',
                            textAlign: TextAlign.center,
                            style: headline.copyWith(
                                color: K.text, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                        const SizedBox(height: 6),
                        const Text(
                          'دوري الفانتازي الرسمي لطلاب طب جامعة كسلا',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _fVariant, fontSize: 12, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // GW ticker pill
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: K.row,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        // plain status dot
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: K.cyan,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('الجولة القادمة (GW1)', style: TextStyle(color: _fVariant, fontSize: 11)),
                             	Text('الموعد النهائي: قريباً',
                                  style: TextStyle(color: K.text, fontSize: 12.5, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ---- Auth card (full-bleed top accent bar) ----
                  Container(
                    decoration: BoxDecoration(
                      color: K.surface,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 20)],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 2,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [_fSecondary, K.cyan, Color(0xFFa1efff)],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                          child: Form(
                            key: _formKey,
                            autovalidateMode: AutovalidateMode.onUserInteraction,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _label('البريد الإلكتروني', Icons.mail_outlined),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            style: const TextStyle(fontSize: 13.5),
                            decoration: _fieldStyle(Icons.mail_outlined, null)
                                .copyWith(hintText: 'example@gmail.com'),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                          ),
                          const SizedBox(height: 12),

                          // password + forgot link (flat row: no nested Expanded)
                          Row(
                            children: [
                              const Icon(Icons.key_outlined, size: 16, color: K.cyan),
                              const SizedBox(width: 5),
                              const Text('كلمة المرور',
                                  style: TextStyle(
                                      color: _fVariant,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500)),
                              const Spacer(),
                              GestureDetector(
                                onTap: () => _toast('تواصل مع الإدارة لاستعادة الدخول'),
                                child: const Text('نسيت الرمز؟',
                                    style: TextStyle(color: K.cyan, fontSize: 11)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            style: const TextStyle(fontSize: 13.5),
                            decoration: _fieldStyle(
                              Icons.vpn_key_outlined,
                              IconButton(
                                icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    size: 20, color: _fOutline),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ).copyWith(hintText: 'كلمة المرور'),
                            validator: (v) =>
                                (v == null || v.length < 6) ? '٦ أحرف على الأقل' : null,
                          ),
                          const SizedBox(height: 12),

                          // remember me (session is persisted by Supabase;
                          // this also prefills the email next launch)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setState(() => _remember = !_remember);
                              _persistRemember();
                            },
                            child: Row(
                              children: [
                                Icon(
                                  _remember
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 18,
                                  color: _remember ? K.cyan : _fOutline,
                                ),
                                const SizedBox(width: 6),
                                const Text('تذكرني على هذا الجهاز',
                                    style: TextStyle(color: _fVariant, fontSize: 12)),
                                const Spacer(),
                                const Text('يبقى الدخول محفوظاً',
                                    style: TextStyle(color: Color(0xFF58667e), fontSize: 10.5)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          if (_signUpMode) ...[
                            // batch dropdown
                            _label('الدفعة والمرحلة السريرية', Icons.groups_outlined),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              initialValue: _batch,
                              isExpanded: true,
                              dropdownColor: _cLowest,
                              icon: const Icon(Icons.expand_more, size: 20, color: _fOutline),
                              hint: const Text('اختر دفعتك',
                                  style: TextStyle(color: _fOutline, fontSize: 12.5)),
                              items: [
                                for (final b in _batches)
                                  DropdownMenuItem(
                                    value: b,
                                    child: Text(
                                      b == 'كادر'
                                          ? 'استشاري / أخصائي / كادر'
                                          : 'الدفعة $b',
                                      style: const TextStyle(fontSize: 13, color: K.text),
                                    ),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _batch = v),
                              validator: (v) => v == null ? 'اختر دفعتك' : null,
                              decoration: _fieldStyle(Icons.sticky_note_2_outlined, null),
                            ),
                            const SizedBox(height: 12),

                            // team name
                            _label('اسم الفريق المفضل (Team Name)', Icons.shield_outlined),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _teamName,
                              textDirection: TextDirection.rtl,
                              style: const TextStyle(fontSize: 13.5),
                              decoration: _fieldStyle(Icons.sports_outlined, null)
                                  .copyWith(hintText: 'مثال: أطباء توتل، نبض كسلا، دكاترة الميدان'),
                              validator: (v) => (v == null || v.trim().length < 3)
                                  ? '٣ أحرف على الأقل'
                                  : null,
                            ),
                            const SizedBox(height: 12),

                            // notice box
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: _cHigh,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.verified, size: 20, color: K.cyan),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'عند إنشاء الحساب تلتحق تلقائياً بالدوري العام ودوري دفعتك. لا حاجة لأي دوريات خارجية.',
                                          style: TextStyle(color: K.text, fontSize: 12, fontWeight: FontWeight.w700, height: 1.45),
                                        ),
                                        const SizedBox(height: 6),
                                        _checkRow('1) الدوري العام لكل اللاعبين'),
                                        const SizedBox(height: 4),
                                        _checkRow('2) دوري دفعتك'),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // primary CTA — action depends on mode
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: K.cyan,
                              foregroundColor: _onPrimaryContainer,
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _loading
                                ? null
                                : () => _signUpMode ? _submit() : _signIn(),
                            icon: _loading
                                ? const SizedBox(
                                    height: 20, width: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: _onPrimaryContainer))
                                : const Icon(Icons.login, size: 22, color: _onPrimaryContainer),
                            label: Text(_signUpMode ? 'إنشاء حساب جديد' : 'تسجيل الدخول',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _onPrimaryContainer)),
                          ),

                          const SizedBox(height: 20),

                          // divider pill
                          Row(
                            children: [
                              const Expanded(child: Divider(color: K.outline, thickness: 1)),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: Text('خيارات إضافية',
                                    style: const TextStyle(color: _fOutline, fontSize: 10.5, letterSpacing: 1)),
                              ),
                              const Expanded(child: Divider(color: K.outline, thickness: 1)),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // sign-in secondary button = mode toggle
                          Container(
                            decoration: BoxDecoration(
                              color: _cHigh,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                foregroundColor: _fSecondary,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: _loading
                                  ? null
                                  : () => setState(() => _signUpMode = !_signUpMode),
                              icon: Icon(
                                  _signUpMode
                                      ? Icons.person_add_alt
                                      : Icons.person_add_alt_1,
                                  size: 18,
                                  color: _fSecondary),
                              label: Text(
                                  _signUpMode
                                      ? 'تسجيل الدخول (لدي حساب بالفعل)'
                                      : 'ليس لدي حساب؟ إنشاء حساب جديد',
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                            ),
                          ),
                          const SizedBox(height: 8),

                          // guest button
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                              foregroundColor: _fVariant,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            onPressed: () => _toast('الدخول كزائر — قريباً في نسخة قادمة'),
                            icon: const Icon(Icons.leaderboard_outlined, size: 18, color: _fVariant),
                            label: const Text('مشاهدة الترتيب قريباً',
                                style: TextStyle(fontSize: 12.5)),
                          ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                  // footer links
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 14,
                    runSpacing: 6,
                    children: const [
                      Text('قواعد الدوري الطبي', style: TextStyle(color: _fOutline, fontSize: 11)),
                      Text('•', style: TextStyle(color: _fOutline, fontSize: 11)),
                      Text('الجوائز الأكاديمية', style: TextStyle(color: _fOutline, fontSize: 11)),
                      Text('•', style: TextStyle(color: _fOutline, fontSize: 11)),
                      Text('لجنة الدعم التقني', style: TextStyle(color: _fOutline, fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'رابطة طلاب كلية الطب - جامعة كسلا © 2025/2026',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF58667e), fontSize: 11),
                  ),
                  const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _checkRow(String text) => Row(
        children: [
          const Icon(Icons.check_circle, size: 15, color: K.gold),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: _fVariant, fontSize: 11)),
        ],
      );
}

/// Radiating pulse ring on the ticker dot (design `animate-ping`).
class OverlappingPing extends StatelessWidget {
  const OverlappingPing({super.key, required this.controller, this.color = K.cyan});
  final AnimationController controller;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Stack(
        alignment: Alignment.center,
        children: [
          // expanding fading ring
          ScaleTransition(
            scale: controller.drive(Tween(begin: 0.6, end: 2.2)
                .chain(CurveTween(curve: Curves.easeOut))),
            child: FadeTransition(
              opacity: controller.drive(Tween(begin: 0.8, end: 0.0)),
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
              ),
            ),
          ),
          Center(
            child: SizedBox(
              width: 12,
              height: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                child: const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
