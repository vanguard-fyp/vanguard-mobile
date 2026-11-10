import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/ai_text.dart';

/// The AI's handover notes, read from the backend payload.
class _Notes {
  _Notes(Map<String, dynamic> raw)
    : hazard = _text(raw['hazard_type']),
      location = _text(raw['location']),
      advised = _text(raw['ai_advised']),
      said = (raw['caller_said'] as List? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();

  final String? hazard;
  final String? location;
  final String? advised;
  final List<String> said;

  static String? _text(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  String get summary => [?hazard, ?location].join(' · ');
}

/// Short notes from the AI assistant for the human helper, so the caller does
/// not have to repeat where they are and what is happening.
///
/// Kept deliberately small so it never crowds the call controls: one line per
/// fact, the latest thing the caller said, and the advice in two lines.
/// "View all" opens the full notes in a sheet; the header folds the card to
/// a single line.
class HandoverNotesCard extends StatefulWidget {
  const HandoverNotesCard({super.key, required this.notes, this.initiallyExpanded = true});

  final Map<String, dynamic> notes;
  final bool initiallyExpanded;

  @override
  State<HandoverNotesCard> createState() => _HandoverNotesCardState();
}

class _HandoverNotesCardState extends State<HandoverNotesCard> {
  late bool _expanded = widget.initiallyExpanded;

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _expanded = !_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final ai = AppTint.of(context, AppTone.assist);
    final n = _Notes(widget.notes);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header: one line, tap to fold ──
          Semantics(
            button: true,
            expanded: _expanded,
            child: InkWell(
              onTap: _toggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(color: ai.bg, shape: BoxShape.circle),
                      child: Icon(Icons.auto_awesome_rounded, size: 14, color: ai.ink),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'AI notes',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: palette.ink),
                    ),
                    if (!_expanded && n.summary.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          n.summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(Icons.expand_more_rounded, size: 20, color: palette.discIcon),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Short notes ──
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: !_expanded
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (n.hazard != null)
                          _Line(icon: Icons.warning_amber_rounded, text: n.hazard!, bold: true),
                        if (n.location != null)
                          _Line(icon: Icons.place_outlined, text: n.location!),
                        if (n.said.isNotEmpty)
                          _Line(icon: Icons.format_quote_rounded, text: '“${n.said.last}”', italic: true),
                        if (n.advised != null)
                          _Line(
                            icon: Icons.check_circle_outline_rounded,
                            text: 'Advised: ${AiText.plain(n.advised!).replaceAll(RegExp(r'\s+'), ' ')}',
                            maxLines: 2,
                            soft: true,
                          ),
                        Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => showHandoverNotesSheet(context, widget.notes),
                              style: TextButton.styleFrom(
                                foregroundColor: palette.discIcon,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                minimumSize: const Size(0, 30),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('View all', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One compact note line: icon + text clamped to [maxLines].
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.text,
    this.maxLines = 1,
    this.bold = false,
    this.italic = false,
    this.soft = false,
  });

  final IconData icon;
  final String text;
  final int maxLines;
  final bool bold;
  final bool italic;
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: palette.discIcon),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                fontStyle: italic ? FontStyle.italic : FontStyle.normal,
                color: soft ? palette.inkSoft : palette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The full notes, for when the helper wants every detail.
Future<void> showHandoverNotesSheet(BuildContext context, Map<String, dynamic> raw) {
  HapticFeedback.selectionClick();
  final palette = HomePalette.of(context);
  final n = _Notes(raw);
  Widget label(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: palette.inkSoft)),
  );

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: palette.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Notes from Vanguard AI',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: palette.ink)),
              if (n.summary.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(n.summary, style: TextStyle(fontSize: 13.5, color: palette.inkSoft)),
              ],
              if (n.said.isNotEmpty) ...[
                label('CALLER SAID'),
                for (final s in n.said)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border(left: BorderSide(color: palette.discIcon, width: 3)),
                    ),
                    child: Text('“$s”',
                        style: TextStyle(fontSize: 14, height: 1.4, fontStyle: FontStyle.italic, color: palette.ink)),
                  ),
              ],
              if (n.advised != null) ...[
                label('AI ALREADY ADVISED'),
                AiText(n.advised!, style: TextStyle(fontSize: 14, height: 1.45, color: palette.ink)),
              ],
              const SizedBox(height: 16),
              Text('Collected by AI — confirm the details with the caller.',
                  style: TextStyle(fontSize: 12, color: palette.inkSoft)),
            ],
          ),
        ),
      ),
    ),
  );
}
