import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/utils/ai_markdown.dart';

/// Renders AI-written text (backend LLM or on-device Gemma) with the light
/// Markdown models tend to emit: **bold**, *italic*, `code`, `# headings`,
/// `- ` / `* ` / `• ` bullets and `1.` numbered lists. Anything else shows as
/// plain text, and stray markers are dropped instead of shown as "**".
///
/// Use [AiText.plain] where formatting cannot be shown — text-to-speech,
/// text fields, single-line labels.
class AiText extends StatelessWidget {
  const AiText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  static final _heading = AiMarkdown.heading;
  static final _bullet = AiMarkdown.bullet;
  static final _numbered = AiMarkdown.numbered;
  static final _inline = AiMarkdown.inline;

  /// [text] without any Markdown: for speech and plain-text widgets.
  static String plain(String text) => AiMarkdown.plain(text);

  /// Inline spans for one line of text.
  static List<InlineSpan> _spans(String line, TextStyle base) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _inline.allMatches(line)) {
      if (m.start > last) {
        spans.add(TextSpan(text: line.substring(last, m.start)));
      }
      if (m.group(2) != null) {
        spans.add(
          TextSpan(
            text: m.group(2),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (m.group(3) != null) {
        spans.add(
          TextSpan(
            text: m.group(3),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m.group(4),
            style: TextStyle(
              fontFamily: 'monospace',
              backgroundColor: base.color?.withValues(alpha: 0.08),
            ),
          ),
        );
      }
      last = m.end;
    }
    if (last < line.length) spans.add(TextSpan(text: line.substring(last)));
    // Unpaired markers ("**Note" cut off mid-stream) are noise, not text.
    return [
      for (final s in spans)
        if (s is TextSpan && s.text != null && s.style == null)
          TextSpan(text: s.text!.replaceAll('**', '').replaceAll('__', ''))
        else
          s,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final lines = text.trim().replaceAll('\r\n', '\n').split('\n');

    // Centred, clamped or single-paragraph text: one rich text block, with
    // bullets as "• " so alignment and maxLines still work.
    final simple =
        textAlign != TextAlign.start ||
        maxLines != null ||
        !lines.any((l) => _bullet.hasMatch(l) || _numbered.hasMatch(l));
    if (simple) {
      final spans = <InlineSpan>[];
      for (var i = 0; i < lines.length; i++) {
        if (i > 0) spans.add(const TextSpan(text: '\n'));
        var line = lines[i];
        final isHeading = _heading.hasMatch(line);
        line = line.replaceFirst(_heading, '');
        final n = _numbered.firstMatch(line);
        if (n != null) {
          line = '${n.group(1)}. ${line.substring(n.end)}';
        } else if (_bullet.hasMatch(line)) {
          line = '• ${line.replaceFirst(_bullet, '')}';
        }
        spans.add(
          TextSpan(
            children: _spans(line, base),
            style: isHeading
                ? const TextStyle(fontWeight: FontWeight.w800)
                : null,
          ),
        );
      }
      return Text.rich(
        TextSpan(children: spans),
        style: base,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    // Left-aligned with lists: one row per line, bullets with a hanging indent.
    final children = <Widget>[];
    for (final raw in lines) {
      if (raw.trim().isEmpty) {
        children.add(SizedBox(height: (base.fontSize ?? 14) * 0.5));
        continue;
      }
      final n = _numbered.firstMatch(raw);
      final isBullet = n == null && _bullet.hasMatch(raw);
      if (n != null || isBullet) {
        final body = n != null
            ? raw.substring(n.end)
            : raw.replaceFirst(_bullet, '');
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: n != null ? 22 : 16,
                  child: Text(n != null ? '${n.group(1)}.' : '•', style: base),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: _spans(body, base)),
                    style: base,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      final isHeading = _heading.hasMatch(raw);
      children.add(
        Padding(
          padding: EdgeInsets.only(bottom: isHeading ? 4 : 2),
          child: Text.rich(
            TextSpan(children: _spans(raw.replaceFirst(_heading, ''), base)),
            style: isHeading
                ? base.copyWith(fontWeight: FontWeight.w800)
                : base,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}
