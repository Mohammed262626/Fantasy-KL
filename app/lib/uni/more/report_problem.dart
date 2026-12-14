import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_info.dart';
import '../../l10n/app_strings.dart';
import '../contact.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// More > Report a problem.
///
/// A short form (optional subject + required message) that is saved on the
/// server — where Admin > Reports reads it back — and then hands the same text
/// to the league admins over WhatsApp. The account, app version and platform
/// are attached automatically, so the admins have the context without asking.
class ReportProblemScreen extends ConsumerStatefulWidget {
  const ReportProblemScreen({super.key});

  @override
  ConsumerState<ReportProblemScreen> createState() =>
      _ReportProblemScreenState();
}

class _ReportProblemScreenState extends ConsumerState<ReportProblemScreen> {
  final _subject = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final s = AppStrings.of(context);
    final message = _message.text.trim();
    if (message.length < 5) {
      showUniToast(context, s.t('Please describe the problem in a few words.'),
          error: true);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _sending = true);

    final subject = _subject.text.trim();
    final info = ref.read(appInfoProvider).value;
    final version = info?.version;
    final platform = defaultTargetPlatform.name;
    final email = ref.read(uniEmailProvider);

    try {
      await ref.read(uniReportSenderProvider)(
        subject: subject,
        message: message,
        appVersion: version,
        platform: platform,
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showUniToast(context, _friendly(s, e), error: true);
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      showUniToast(context,
          s.t('Could not send the report. Check your connection.'),
          error: true);
      return;
    }

    // Saved on the server — now open the WhatsApp chat with the same text.
    final text = _compose(
      subject: subject,
      message: message,
      email: email,
      version: version,
      platform: platform,
    );
    try {
      await ref.read(uniUrlOpenerProvider)(uniWhatsAppUri(text: text));
    } catch (_) {
      // If WhatsApp is missing the report is still safely stored server-side.
    }

    if (!mounted) return;
    setState(() => _sending = false);
    showUniToast(
      context,
      s.t('Report saved. WhatsApp is opening so you can send it to the admins.'),
    );
    if (context.canPop()) context.pop();
  }

  String _compose({
    required String subject,
    required String message,
    required String email,
    String? version,
    required String platform,
  }) {
    final b = StringBuffer();
    b.writeln(subject.isEmpty ? 'Problem report' : 'Problem report: $subject');
    b.writeln();
    b.writeln(message);
    b.writeln();
    b.writeln('— $email');
    b.write('v${version ?? '—'} · $platform');
    return b.toString();
  }

  String _friendly(AppStrings s, PostgrestException e) {
    final m = e.message;
    if (m.contains('too_many_reports')) {
      return s.t('You have reached the limit of 3 reports an hour.');
    }
    if (m.contains('report_too_soon')) {
      return s.t('Please wait a moment before sending another report.');
    }
    if (m.contains('message_too_short')) {
      return s.t('Please describe the problem in a few words.');
    }
    if (m.contains('message_too_long')) {
      return s.t('The message is too long.');
    }
    if (m.contains('auth_required')) {
      return s.t('Please sign in again.');
    }
    return s.t('Could not send the report. Check your connection.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final info = ref.watch(appInfoProvider).value;
    final email = ref.watch(uniEmailProvider);
    final platform = defaultTargetPlatform.name;
    final meta = 'v${info?.version ?? '—'} · $platform · $email';

    return Scaffold(
      backgroundColor: Uni.bg,
      appBar: AppBar(
        backgroundColor: Uni.bg,
        foregroundColor: Uni.text,
        elevation: 0,
        title: Text(s.t('Report a problem'), style: Uni.title(18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: Uni.card(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.support_agent_rounded, size: 20, color: Uni.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.t('Tell the admins what went wrong.'),
                          style: Uni.body(12.5, color: Uni.text)),
                      const SizedBox(height: 4),
                      Text(
                        s.t('Your report is saved and opens a WhatsApp chat with the league admins.'),
                        style: Uni.body(10.5, color: Uni.dim),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _label(s.t('Subject'), s.t('Optional')),
          const SizedBox(height: 6),
          _field(
            controller: _subject,
            hint: s.t('e.g. The score is wrong'),
            maxLength: 120,
            maxLines: 1,
          ),
          const SizedBox(height: 14),
          _label(s.t('Message'), s.t('Required')),
          const SizedBox(height: 6),
          _field(
            controller: _message,
            hint: s.t('Describe the problem…'),
            maxLength: 2000,
            maxLines: 6,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: Uni.card(color: Uni.surface2),
            child: Row(
              children: [
                Icon(Icons.attachment_rounded, size: 15, color: Uni.faint),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${s.t('Attached')}: $meta',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.num(8.5, color: Uni.faint),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(_sending ? s.t('Sending…') : s.t('Send report')),
              style: FilledButton.styleFrom(
                backgroundColor: Uni.accent,
                foregroundColor: Uni.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                textStyle: Uni.title(13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String label, String hint) => Row(
        children: [
          Text(label, style: Uni.title(13)),
          const SizedBox(width: 6),
          Text(hint, style: Uni.num(8, color: Uni.faint)),
        ],
      );

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required int maxLength,
    required int maxLines,
  }) {
    return TextField(
      controller: controller,
      maxLength: maxLength,
      maxLines: maxLines,
      textCapitalization: TextCapitalization.sentences,
      style: Uni.body(12.5),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: Uni.body(11, color: Uni.faint),
        filled: true,
        fillColor: Uni.surface,
        counterStyle: Uni.num(8, color: Uni.faint),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Uni.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Uni.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Uni.accent),
        ),
      ),
    );
  }
}
