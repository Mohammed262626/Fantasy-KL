import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/app_update.dart';
import '../../core/notifications.dart';
import '../../core/push.dart';
import '../../core/skeleton.dart';
import '../../core/skeleton_pages.dart';
import '../../core/paper_theme.dart';
import '../../core/theme.dart';
import '../../core/theme_mode.dart';
import '../home/home_providers.dart';
import '../pitch/pitch_providers.dart';

/// حسابي والإعدادات — My Profile & Settings (design/04-my-profile)
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  NotificationPrefs? _notifPrefs;
  bool _notifEnabled = false;
  bool _notifBusy = false;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final prefs = await NotificationService.instance.prefs();
    final enabled = await NotificationService.instance.areEnabled();
    if (!mounted) return;
    setState(() {
      _notifPrefs = prefs;
      _notifEnabled = enabled;
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  Future<void> _requestPermission() async {
    if (_notifBusy) return;
    setState(() => _notifBusy = true);
    final granted = await NotificationService.instance.requestPermission();
    if (!mounted) return;
    setState(() {
      _notifEnabled = granted;
      _notifBusy = false;
    });
    if (!granted) {
      _snack('الإشعارات معطلة — فعّلها من إعدادات النظام');
    }
  }

  /// Fires a notification immediately so the manager can confirm it works.
  Future<void> _sendTest() async {
    if (_notifBusy) return;
    setState(() => _notifBusy = true);
    final ok = await NotificationService.instance.showTest();
    final enabled = await NotificationService.instance.areEnabled();
    if (!mounted) return;
    setState(() {
      _notifBusy = false;
      _notifEnabled = enabled;
    });
    if (!ok) {
      _snack('ما قدرنا نرسل التنبيه — تأكد من إذن الإشعارات في إعدادات النظام');
    }
  }

  Future<void> _toggle(NotifKey key, bool value) async {
    if (!_notifEnabled) {
      final granted = await NotificationService.instance.requestPermission();
      if (!mounted) return;
      setState(() => _notifEnabled = granted);
      if (!granted) {
        _snack('لم يتم منح إذن الإشعارات');
        return;
      }
    }

    await NotificationService.instance.setPref(key, value);
    final prefs = await NotificationService.instance.prefs();
    if (!mounted) return;
    setState(() => _notifPrefs = prefs);

    if (key == NotifKey.master) {
      if (!value) {
        await NotificationService.instance.cancelAll();
      } else {
        await NotificationService.instance
            .scheduleDeadline(ref.read(openGameweekProvider).value);
      }
    } else if (key == NotifKey.deadline) {
      await NotificationService.instance
          .scheduleDeadline(ref.read(openGameweekProvider).value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    final headline = Theme.of(context).textTheme.headlineSmall;

    final profileAsync = ref.watch(myProfileProvider);
    final entryAsync = ref.watch(entryProvider);
    final infoAsync = ref.watch(appInfoProvider);
    final pendingAsync = ref.watch(pendingUpdateProvider);

    final firstLoad = (profileAsync.isLoading && !profileAsync.hasValue) ||
        (entryAsync.isLoading && !entryAsync.hasValue) ||
        (infoAsync.isLoading && !infoAsync.hasValue);
    if (firstLoad) {
      return Scaffold(
        appBar: AppBar(title: const Text('حسابي والإعدادات')),
        body: const ProfileSkeleton(),
      );
    }

    final profile = profileAsync.value;
    final entry = entryAsync.value;
    final info = infoAsync.value;
    final release = pendingAsync.asData?.value;

    final displayName =
        (profile?['display_name'] as String?)?.trim().isNotEmpty == true
            ? profile!['display_name'] as String
            : (user?.email ?? 'غير مسجل');
    final batch = (profile?['batch'] as String?) ?? '';
    final team = entry?.name;

    return Scaffold(
      appBar: AppBar(title: const Text('حسابي والإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // identity
          Container(
            padding: const EdgeInsets.all(20),
            decoration: kCard(radius: KRadius.xl),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: K.row,
                  child: Icon(Icons.person, size: 40, color: K.cyan),
                ),
                const SizedBox(height: 12),
                Text(displayName,
                    textAlign: TextAlign.center,
                    style: headline?.copyWith(fontWeight: FontWeight.w700)),
                if (team != null && team.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(team,
                      style: TextStyle(color: K.textDim, fontSize: 13)),
                ],
                if (batch.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: K.badgeBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: K.cyan.withValues(alpha: 0.3)),
                    ),
                    child: Text('دفعة $batch',
                        style: TextStyle(
                            color: K.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // game stats teaser
          Container(
            padding: const EdgeInsets.all(16),
            decoration: kCard(color: K.row),
            child: Text(
              'إحصائياتك تظهر بعد مشاركتك في أول جولة',
              style: TextStyle(color: K.textDim, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),

          _notificationsCard(),

          // actions
          _updateTile(context, ref, pendingAsync.value),
          _themeTile(context, ref),
          _ActionTile(
            icon: Icons.menu_book_outlined,
            label: 'قواعد اللعبة',
            onTap: () => GoRouter.of(context).push('/rules'),
          ),
          _ActionTile(
            icon: Icons.logout,
            label: 'تسجيل الخروج',
            danger: true,
            onTap: () async {
              // Unregister the push device while the session is still valid.
              await PushService.instance.unregisterMyDevices();
              try {
                await db.auth.signOut();
              } catch (_) {
                // offline / already-revoked token: still leave the session UI
              }
              await NotificationService.instance.cancelAll();
              if (context.mounted) GoRouter.of(context).go('/login');
            },
          ),
          const SizedBox(height: 6),

          // about / version
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: kCard(radius: KRadius.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: K.cyan),
                    const SizedBox(width: 8),
                    const Text('حول التطبيق',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    const Spacer(),
                    IconButton(
                      tooltip: 'تحقق من التحديث',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        ref.invalidate(appReleaseProvider);
                        ref.invalidate(pendingUpdateProvider);
                      },
                      icon: Icon(Icons.refresh, size: 18, color: K.textDim),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('الإصدار',
                        style: TextStyle(color: K.textDim, fontSize: 12)),
                    const Spacer(),
                    if (info == null)
                      const SkeletonLine(width: 70, height: 10)
                    else
                      Text(appVersionLabel(info),
                          style: TextStyle(
                              color: K.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 8),
                if (pendingAsync.isLoading && !pendingAsync.hasValue)
                  const SkeletonLine(width: 150, height: 10)
                else if (release != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text('إصدار جديد ${release.tag} متاح',
                            style: TextStyle(
                                color: K.emerald,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ),
                      TextButton(
                        onPressed: () {
                          if (release.url.isEmpty) return;
                          launchUrl(Uri.parse(release.url),
                              mode: LaunchMode.externalApplication);
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: K.primary,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('تحميل',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  )
                else
                  Text('أنت على آخر إصدار',
                      style: TextStyle(color: K.textDim, fontSize: 12)),
                const SizedBox(height: 6),
                Text('KaMSA Fantasy KL',
                    style: TextStyle(color: K.textDim, fontSize: 10.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _notificationsCard() {
    final prefs = _notifPrefs;
    final master = prefs?.master ?? true;

    Widget toggle(NotifKey key, String title, IconData icon, {String? subtitle}) {
      return SwitchListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
        secondary: Icon(icon, size: 20, color: master ? K.cyan : K.textDim),
        title: Text(title, style: const TextStyle(fontSize: 13)),
        subtitle: subtitle == null
            ? null
            : Text(subtitle,
                style: TextStyle(fontSize: 10.5, color: K.textDim)),
        value: prefs?.enabled(key) ?? true,
        onChanged:
            prefs == null ? null : (v) => _toggle(key, v),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: kCard(radius: KRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_active_outlined,
                  size: 18, color: K.cyan),
              const SizedBox(width: 8),
              const Text('الإشعارات',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const Spacer(),
              TextButton(
                onPressed: _notifBusy ? null : _sendTest,
                style: TextButton.styleFrom(
                  foregroundColor: K.cyan,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('جرّب التنبيه',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              ),
              if (!_notifEnabled)
                TextButton(
                  onPressed: _notifBusy ? null : _requestPermission,
                  style: TextButton.styleFrom(
                    foregroundColor: K.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('تفعيل الإذن',
                      style: TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
            ],
          ),
          if (!_notifEnabled)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                'إذن الإشعارات غير مفعّل — فعّله لتصل التذكيرات والنتائج.',
                style: TextStyle(fontSize: 10.5, color: K.amber),
              ),
            )
          else
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                PushService.instance.active
                    ? 'الإشعارات مفعّلة وتصل من السيرفر حتى والتطبيق مقفول.'
                    : 'الإشعارات مفعّلة على الجهاز (تصل والتطبيق مفتوح أو في الخلفية).',
                style: TextStyle(fontSize: 10.5, color: K.textDim),
              ),
            ),
          toggle(NotifKey.master, 'كل الإشعارات', Icons.notifications,
              subtitle: 'مفتاح رئيسي لكل الفئات'),
          toggle(NotifKey.deadline, 'موعد الجولة', Icons.schedule,
              subtitle: 'قبل ٢٤ ساعة وقبل ساعة'),
          toggle(NotifKey.results, 'نتائج الجولات', Icons.emoji_events_outlined,
              subtitle: 'عند نشر نتائج جولة جديدة'),
          toggle(NotifKey.transfers, 'تأكيد الانتقالات', Icons.swap_horiz,
              subtitle: 'بعد كل دفعة انتقالات'),
          toggle(NotifKey.updates, 'تحديثات التطبيق', Icons.system_update_outlined,
              subtitle: 'عند توفر إصدار جديد'),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.label, required this.onTap, this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: K.navy,
        borderRadius: KRadius.lg,
        child: InkWell(
          onTap: onTap,
          borderRadius: KRadius.lg,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(borderRadius: KRadius.lg, border: Border.all(color: K.divider)),
            child: Row(
              children: [
                Icon(icon, color: danger ? K.red : K.cyan, size: 22),
                const SizedBox(width: 12),
                Text(label, style: TextStyle(color: danger ? K.red : K.text, fontWeight: FontWeight.w600)),
                const Spacer(),
                Icon(Icons.chevron_left, color: K.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
/// Theme switch: نظام / نهاري / ليلي — stored locally.
Widget _themeTile(BuildContext context, WidgetRef ref) {
  final mode = ref.watch(themeModeProvider);
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
      decoration: BoxDecoration(
        color: K.navy,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: K.outline, width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PIcon(mode == ThemeMode.dark ? PIconType.star : PIconType.ball,
                  size: 18, color: K.cyan),
              const SizedBox(width: 10),
              Text('المظهر', style: TextStyle(color: K.text, fontWeight: FontWeight.w800, fontSize: 14)),
              const Spacer(),
              Text(themeModeLabel(mode), style: TextStyle(color: K.textDim, fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final m in [ThemeMode.system, ThemeMode.light, ThemeMode.dark]) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => ref.read(themeModeProvider.notifier).set(m),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: mode == m ? K.cyan : Colors.transparent,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: K.outline, width: 1.4),
                      ),
                      child: Text(
                        themeModeLabel(m),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: mode == m ? K.canvas : K.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  );
}

/// Row that opens the in-app updater and says what is available.
Widget _updateTile(BuildContext context, WidgetRef ref, AppRelease? release) {
  final hasUpdate = release != null;
  return _ActionTile(
    icon: hasUpdate ? Icons.system_update : Icons.check_circle_outline_rounded,
    label: hasUpdate ? 'تحديث ${release.version} متاح — نزّله من هنا' : 'التطبيق محدّث',
    onTap: () => GoRouter.of(context).go('/update'),
  );
}
