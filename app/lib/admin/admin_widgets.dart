import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme.dart';

String adminDate(dynamic value) {
  if (value == null) return '—';
  final dt = value is DateTime ? value : DateTime.tryParse(value.toString());
  if (dt == null) return '—';
  return DateFormat('yyyy-MM-dd HH:mm').format(dt.toLocal());
}

/// Workflow stage of a fixture (`uni_match_overview.stage`) → Arabic label + colour.
(String, Color) adminStage(dynamic stage) {
  switch (stage) {
    case 'lineups':
      return ('التشكيلات', K.amber);
    case 'live':
      return ('مباشرة', K.emerald);
    case 'review':
      return ('مراجعة', K.amber);
    case 'published':
      return ('منشورة', K.emerald);
    case 'scheduled':
      return ('مجدولة', K.textDim);
    default:
      return ('—', K.textDim);
  }
}

class AdminBadge extends StatelessWidget {
  const AdminBadge(this.label, this.color, {super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

InputDecoration adminField(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: K.panel,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: K.lineDark),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: K.lineDark),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: K.cyan),
      ),
    );

void adminSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message),
    duration: const Duration(seconds: 4),
    backgroundColor: error ? K.red : K.emerald,
  ));
}

class AdminCard extends StatelessWidget {
  const AdminCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: kCard(radius: KRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(title!,
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800)),
                ),
                ?trailing,
              ],
            ),
            SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

class AdminStatCard extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  AdminStatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon = Icons.insights,
    this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: kCard(radius: KRadius.lg),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (accent ?? K.cyan).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent ?? K.cyan, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(label,
                    style: TextStyle(color: K.textDim, fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AdminSectionTitle extends StatelessWidget {
  const AdminSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(text,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
    );
  }
}