import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme.dart';
import 'admin_providers.dart';
import 'pages/dashboard_page.dart';
import 'pages/fixtures_page.dart';
import 'pages/gameweeks_page.dart';
import 'pages/managers_page.dart';
import 'pages/news_page.dart';
import 'pages/players_page.dart';
import 'pages/reports_page.dart';
import 'pages/stats_page.dart';

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KaMSA Admin',
      debugShowCheckedModeBanner: false,
      theme: buildKamsaTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AdminGate(),
    );
  }
}

class AdminGate extends ConsumerWidget {
  const AdminGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionAsync = ref.watch(adminSessionProvider);
    if (sessionAsync.isLoading && !sessionAsync.hasValue) {
      return const _Loading();
    }

    final session = sessionAsync.value;
    if (session == null) return const AdminLoginPage();

    final profileAsync = ref.watch(adminProfileProvider);
    if (profileAsync.isLoading && !profileAsync.hasValue) {
      return const _Loading();
    }

    final profile = profileAsync.value;
    if (profile == null || profile['role'] != 'admin') {
      return _NotAdminPage(email: session.user.email ?? '');
    }
    return AdminShell(profile: profile);
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: K.canvas,
      body: Center(child: CircularProgressIndicator(color: K.cyan)),
    );
  }
}

class AdminLoginPage extends ConsumerStatefulWidget {
  const AdminLoginPage({super.key});

  @override
  ConsumerState<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends ConsumerState<AdminLoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'تعذر الاتصال — تحقق من الشبكة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: K.canvas,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(24),
            decoration: kCard(radius: KRadius.xl),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.admin_panel_settings,
                      color: K.cyan, size: 44),
                  const SizedBox(height: 10),
                  const Text('KaMSA Admin',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('دخول لوحة التحكم',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: K.textDim, fontSize: 12)),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                        labelText: 'البريد الإلكتروني',
                        border: OutlineInputBorder()),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                        labelText: 'كلمة المرور',
                        border: OutlineInputBorder()),
                    validator: (v) =>
                        (v == null || v.length < 6) ? '٦ أحرف على الأقل' : null,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: K.red, fontSize: 12)),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                        backgroundColor: K.cyan,
                        foregroundColor: K.canvas,
                        minimumSize: const Size.fromHeight(48)),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child:
                                CircularProgressIndicator(strokeWidth: 2))
                        : const Text('تسجيل الدخول',
                            style: TextStyle(fontWeight: FontWeight.w800)),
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

class _NotAdminPage extends StatelessWidget {
  const _NotAdminPage({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: K.canvas,
      body: Center(
        child: Container(
          width: 380,
          padding: const EdgeInsets.all(24),
          decoration: kCard(radius: KRadius.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.block, color: K.red, size: 44),
              const SizedBox(height: 12),
              const Text('لا تملك صلاحية الأدمن',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(email,
                  style: TextStyle(color: K.textDim, fontSize: 12)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Supabase.instance.client.auth.signOut(),
                style: FilledButton.styleFrom(backgroundColor: K.red),
                child: const Text('تسجيل الخروج'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key, required this.profile});

  final Map<String, dynamic> profile;

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  int _index = 0;

  static const _titles = [
    'لوحة التحكم',
    'الجولات',
    'المباريات',
    'اللاعبون',
    'إدخال الإحصائيات',
    'الأخبار',
    'البلاغات',
    'المدراء',
  ];

  static const _icons = [
    Icons.dashboard_outlined,
    Icons.calendar_month_outlined,
    Icons.sports_soccer,
    Icons.groups_outlined,
    Icons.assignment_outlined,
    Icons.campaign_outlined,
    Icons.flag_outlined,
    Icons.manage_accounts_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final pages = const [
      DashboardPage(),
      GameweeksPage(),
      FixturesPage(),
      PlayersPage(),
      StatsPage(),
      NewsPage(),
      ReportsPage(),
      ManagersPage(),
    ];

    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.header,
        title: Text(_titles[_index]),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: Text(
                (widget.profile['display_name'] ?? 'Admin').toString(),
                style: TextStyle(fontSize: 12, color: K.textDim),
              ),
            ),
          ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout, size: 20),
          ),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            extended: wide,
            backgroundColor: K.navy,
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            labelType: wide
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            destinations: [
              for (var i = 0; i < _titles.length; i++)
                NavigationRailDestination(
                  icon: Icon(_icons[i]),
                  label: Text(_titles[i]),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: IndexedStack(index: _index, children: pages)),
        ],
      ),
    );
  }
}