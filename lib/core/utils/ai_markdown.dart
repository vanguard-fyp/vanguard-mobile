/// The light Markdown AI models emit (backend LLM, on-device Gemma), shared
/// by the AiText widget and by places that need plain text (speech, form
/// fields, one-line labels).
abstract final class AiMarkdown {
  static final heading = RegExp(r'^\s{0,3}#{1,6}\s+');
  static final bullet = RegExp(r'^\s*[-*•]\s+');
  static final numbered = RegExp(r'^\s*(\d{1,2})[.)]\s+');

  /// **bold** / __bold__ (group 2), *italic* (group 3 — not "* " bullets or
  /// "2 * 3"), `code` (group 4).
  static final inline = RegExp(
    r'(\*\*|__)(.+?)\1|(?<![\w*])\*(?!\s)(.+?)(?<![\s*])\*(?![\w*])|`([^`]+)`',
  );

  /// [text] without any Markdown: headings, bullets and emphasis markers
  /// removed, numbered items kept as "1. …".
  static String plain(String text) {
    final lines = text.replaceAll('\r\n', '\n').split('\n').map((line) {
      var l = line.replaceFirst(heading, '');
      final n = numbered.firstMatch(l);
      if (n != null) {
        l = '${n.group(1)}. ${l.substring(n.end)}';
      } else {
        l = l.replaceFirst(bullet, '');
      }
      l = l.replaceAllMapped(
        inline,
        (m) => m.group(2) ?? m.group(3) ?? m.group(4) ?? '',
      );
      return l.replaceAll('**', '').replaceAll('__', '').trimRight();
    });
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }
}
