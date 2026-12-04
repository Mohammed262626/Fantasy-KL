import 'package:flutter/material.dart';

import 'paper_theme.dart';

/// Alert dialog in the «ورق كسلا» identity.
///
/// The stock dialog takes the theme surface, which in night mode is the same
/// near-black as the page — reading as a black screen. This one is always a
/// clearly separate sheet: paper by day, a lifted night sheet after dark, with
/// a 2px ink edge and an explicit field fill.
class PaperDialog extends StatelessWidget {
  const PaperDialog({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
  });

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: P.paperShade,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: P.ink, width: 2),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: title == null
          ? null
          : DefaultTextStyle.merge(
              style: pTitle(16),
              child: title!,
            ),
      content: content == null
          ? null
          : DefaultTextStyle.merge(
              style: pBody(13, color: P.inkSoft),
              child: content!,
            ),
      actions: actions,
    );
  }
}

/// Text field styled for a [PaperDialog] — the fill is the page colour so the
/// input never disappears into the sheet.
class PaperField extends StatelessWidget {
  const PaperField({
    super.key,
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      style: pBody(13.5),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: pBody(12.5, color: P.muted),
        filled: true,
        fillColor: P.paper,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: P.ink, width: 1.6),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: P.ink, width: 1.6),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: P.green, width: 2),
        ),
      ),
    );
  }
}

/// Paper-styled filled action, used inside [PaperDialog].
class PaperDialogAction extends StatelessWidget {
  const PaperDialogAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    if (!primary) {
      return TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(foregroundColor: P.muted),
        child: Text(label, style: pLabel(12, color: P.inkSoft)),
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: P.green,
        foregroundColor: P.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      child: Text(label, style: pTitle(12.5, color: P.paper)),
    );
  }
}