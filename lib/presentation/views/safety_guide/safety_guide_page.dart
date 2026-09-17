import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/data/model/home/safety_guide.dart';
import 'package:vanguard_mobile/data/static/safety_guide_data.dart';

/// A calm, reassuring step-by-step safety guide for a single [disasterType].
///
/// Content is loaded synchronously and offline from [SafetyGuideData]. The
/// three lifecycle phases (Before / During / After) are shown as tabs, with an
/// always-visible emergency hotline strip pinned to the bottom.
class SafetyGuidePage extends StatefulWidget {
  const SafetyGuidePage({super.key, required this.disasterType});

  final String disasterType;

  @override
  State<SafetyGuidePage> createState() => _SafetyGuidePageState();
}

class _SafetyGuidePageState extends State<SafetyGuidePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  SafetyGuideContent? _content;

  @override
  void initState() {
    super.initState();
    _content = SafetyGuideData.get(widget.disasterType);
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Colours the three phases distinctly, all sourced from the theme.
  Color _phaseColor(BuildContext context, int index) {
    final sem = AppSemanticColors.of(context);
    switch (index) {
      case 0:
        return Theme.of(context).colorScheme.primary; // Before
      case 1:
        return sem.warning; // During
      case 2:
      default:
        return sem.success; // After
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _content;
    if (content == null) {
      return _UnavailableScaffold(disasterType: widget.disasterType);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.disasterType),
        actions: [
          IconButton(
            tooltip: 'Share guide',
            icon: const Icon(Icons.share_rounded),
            onPressed: () => _shareGuide(content),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Before'),
            Tab(text: 'During'),
            Tab(text: 'After'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          for (var i = 0; i < content.phases.length && i < 3; i++)
            _PhaseView(
              phase: content.phases[i],
              accent: _phaseColor(context, i),
            ),
        ],
      ),
    );
  }

  Future<void> _shareGuide(SafetyGuideContent content) async {
    final buffer = StringBuffer()
      ..writeln('${content.disasterType} — Safety Guide')
      ..writeln();
    for (final phase in content.phases) {
      buffer.writeln(phase.label.toUpperCase());
      for (var i = 0; i < phase.steps.length; i++) {
        buffer.writeln('${i + 1}. ${phase.steps[i]}');
      }
      buffer.writeln();
    }
    buffer
      ..writeln('Emergency hotlines:')
      ..writeln(
        'Bomba 994 · Police/Ambulance 999 · '
        'APM Civil Defence 991 · NADMA 1-800-88-2987',
      )
      ..writeln()
      ..write('Shared from Vanguard.');

    await SharePlus.instance.share(
      ShareParams(
        text: buffer.toString(),
        subject: '${content.disasterType} Safety Guide',
      ),
    );
  }
}

// ── Phase view ─────────────────────────────────────────────────────────────

class _PhaseView extends StatelessWidget {
  const _PhaseView({required this.phase, required this.accent});

  final GuidePhase phase;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      itemCount: phase.steps.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return TweenAnimationBuilder<double>(
          key: ValueKey('${phase.label}-$index'),
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 250 + index * 60),
          curve: Curves.easeOut,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 10),
              child: child,
            ),
          ),
          child: _StepTile(
            number: index + 1,
            text: phase.steps[index],
            accent: accent,
          ),
        );
      },
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.text,
    required this.accent,
  });

  final int number;
  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelLarge?.copyWith(
                color: accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Unavailable fallback ─────────────────────────────────────────────────────

class _UnavailableScaffold extends StatelessWidget {
  const _UnavailableScaffold({required this.disasterType});

  final String disasterType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(disasterType)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.menu_book_rounded,
                size: 48,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                'Guide not available',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'We don\u2019t have a safety guide for "$disasterType" yet. '
                'In an emergency, call 999.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
