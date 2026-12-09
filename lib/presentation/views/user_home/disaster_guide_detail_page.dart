import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/data/service/user/kit_checklist_store.dart';
import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/data/static/hazard_guide_visuals.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';

class DisasterGuideArgs {
  const DisasterGuideArgs({
    required this.icon,
    required this.label,
    required this.index,
  });

  final IconData icon;
  final String label;
  final int index;
}

/// The hazard's bundled photo (`assets/images/hazards/<slug>.jpg`), falling
/// back to its navy [HazardArt] when no photo is bundled. Shared by the home
/// carousel look, the guide list and this page.
class HazardPhoto extends StatelessWidget {
  const HazardPhoto({
    super.key,
    required this.guide,
    this.iconSize = 32,
    this.iconAlignment = Alignment.center,
    this.iconPadding = EdgeInsets.zero,
  });

  final HazardGuide guide;
  final double iconSize;
  final AlignmentGeometry iconAlignment;
  final EdgeInsetsGeometry iconPadding;

  @override
  Widget build(BuildContext context) {
    final slug = guide.label.toLowerCase().replaceAll(' ', '_');
    return Image.asset(
      'assets/images/hazards/$slug.jpg',
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => HazardArt(
        hazard: guide.label,
        icon: guide.icon,
        iconSize: iconSize,
        iconAlignment: iconAlignment,
        iconPadding: iconPadding,
      ),
    );
  }
}

class SeverityPill extends StatelessWidget {
  const SeverityPill({super.key, required this.guide, this.onImage = false});

  final HazardGuide guide;

  /// On artwork: solid surface background so it stays readable.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final tint = guide.isDanger
        ? AppTint(
            AppColors.criticalBrick.withValues(alpha: 0.12),
            AppColors.criticalBrick,
          )
        : AppTint.of(context, AppTone.caution);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: onImage ? HomePalette.of(context).surface : tint.bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        guide.severityLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: tint.ink,
        ),
      ),
    );
  }
}

/// The three things a guide offers, each behind its own tab button.
enum _Section { dos, donts, kit }

/// A soft section tint: pastel wash plus a readable ink, in both themes.
AppTint _softTint(BuildContext context, AppTint light) {
  if (Theme.of(context).brightness == Brightness.light) return light;
  final ink = Color.lerp(light.ink, Colors.white, 0.35)!;
  return AppTint(ink.withValues(alpha: 0.16), ink);
}

/// Detail view for a single disaster guide, on one screen: artwork hero, the
/// one tip to remember, and three tab buttons (what to do, what to avoid,
/// emergency kit). The chosen section blooms out of its button below as a
/// grid of icon tiles with short labels; tapping a tile shows the full
/// sentence. Kit tiles tick off as packed and are kept on the phone.
class DisasterGuideDetailPage extends StatefulWidget {
  final IconData icon;
  final String label;
  final int index;

  const DisasterGuideDetailPage({
    super.key,
    required this.icon,
    required this.label,
    required this.index,
  });

  @override
  State<DisasterGuideDetailPage> createState() =>
      _DisasterGuideDetailPageState();
}

class _DisasterGuideDetailPageState extends State<DisasterGuideDetailPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  final _contentKey = GlobalKey();
  final _buttonKeys = {for (final s in _Section.values) s: GlobalKey()};
  _Section _section = _Section.dos;
  Offset _origin = Offset.zero;
  int? _detail;
  Set<String> _packed = {};

  HazardGuide? get _guide =>
      (widget.index >= 0 && widget.index < kHazardGuides.length)
      ? kHazardGuides[widget.index]
      : null;

  @override
  void initState() {
    super.initState();
    final guide = _guide;
    if (guide == null) return;
    KitChecklistStore.load(guide.label).then((packed) {
      if (!mounted) return;
      // Ignore ticks for items no longer in the guide.
      setState(() => _packed = packed.intersection(guide.supplies.toSet()));
    });
    // The page's one entrance moment: the first section blooms in.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bloomFrom(_section);
    });
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  /// Grows the content out of [section]'s button.
  void _bloomFrom(_Section section) {
    final content =
        _contentKey.currentContext?.findRenderObject() as RenderBox?;
    final button =
        _buttonKeys[section]?.currentContext?.findRenderObject() as RenderBox?;
    if (content != null && button != null) {
      _origin = content.globalToLocal(
        button.localToGlobal(button.size.center(Offset.zero)),
      );
    }
    if (MediaQuery.of(context).disableAnimations) {
      _reveal.value = 1;
    } else {
      _reveal.forward(from: 0);
    }
  }

  void _select(_Section section) {
    if (section == _section) return;
    HapticFeedback.selectionClick();
    setState(() {
      _section = section;
      _detail = null;
    });
    _bloomFrom(section);
  }

  void _showDetail(int i) {
    HapticFeedback.selectionClick();
    setState(() => _detail = _detail == i ? null : i);
  }

  void _togglePacked(String item) {
    final guide = _guide;
    if (guide == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _packed = {..._packed};
      if (!_packed.remove(item)) _packed.add(item);
    });
    KitChecklistStore.save(guide.label, _packed);
  }

  void _resetKit() {
    final guide = _guide;
    if (guide == null) return;
    setState(() => _packed = {});
    KitChecklistStore.save(guide.label, _packed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final guide = _guide;

    final appBar = AppBar(
      backgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        tooltip: 'Back',
        icon: Icon(Icons.chevron_left, color: palette.ink),
        onPressed: () => Navigator.pop(context),
      ),
      title: Text(
        widget.label,
        style: TextStyle(
          color: palette.ink,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    if (guide == null) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: appBar,
        body: Center(
          child: Text(
            'Guide not available.',
            style: TextStyle(color: palette.inkSoft),
          ),
        ),
      );
    }

    final tints = {
      _Section.dos: AppTint.of(context, AppTone.aid),
      _Section.donts: _softTint(
        context,
        const AppTint(Color(0xFFFBE9E7), AppColors.criticalBrick),
      ),
      _Section.kit: AppTint(palette.disc, palette.discIcon),
    };
    final items = switch (_section) {
      _Section.dos => guide.dosList,
      _Section.donts => guide.dontsList,
      _Section.kit => guide.supplies,
    };

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          _Hero(guide: guide),
          const SizedBox(height: 14),
          _QuickTip(text: guide.quickTip),
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (section, icon, label, detail) in [
                (
                  _Section.dos,
                  Icons.check_rounded,
                  'What to do',
                  '${guide.dosList.length} steps',
                ),
                (
                  _Section.donts,
                  Icons.close_rounded,
                  'What to avoid',
                  '${guide.dontsList.length} to avoid',
                ),
                (
                  _Section.kit,
                  Icons.backpack_rounded,
                  'Emergency kit',
                  '${_packed.length}/${guide.supplies.length} packed',
                ),
              ])
                Expanded(
                  child: _GuideAction(
                    circleKey: _buttonKeys[section]!,
                    icon: icon,
                    label: label,
                    detail: detail,
                    tint: tints[section]!,
                    selected: _section == section,
                    onTap: () => _select(section),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          AnimatedBuilder(
            animation: _reveal,
            builder: (context, child) => ClipPath(
              clipper: _BloomClip(
                origin: _origin,
                progress: Curves.easeInOutCubic.transform(_reveal.value),
              ),
              child: _SectionTiles(
                key: _contentKey,
                section: _section,
                guide: guide,
                items: items,
                tint: tints[_section]!,
                progress: _reveal.value,
                detail: _detail,
                packed: _packed,
                onTap: (i) => _section == _Section.kit
                    ? _togglePacked(items[i])
                    : _showDetail(i),
                onLongPress: _showDetail,
                onReset: _resetKit,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A circle growing out of [origin] (the tapped button, usually just above
/// the box) until it covers the whole box.
class _BloomClip extends CustomClipper<Path> {
  const _BloomClip({required this.origin, required this.progress});

  final Offset origin;
  final double progress;

  @override
  Path getClip(Size size) {
    final corners = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ];
    final maxRadius = corners
        .map((c) => (c - origin).distance)
        .reduce(math.max);
    final radius = lerpDouble(0, maxRadius, progress)!;
    return Path()..addOval(Rect.fromCircle(center: origin, radius: radius));
  }

  @override
  bool shouldReclip(_BloomClip old) =>
      old.progress != progress || old.origin != origin;
}

/// Round tab button with a caption and a count, the whole column tappable.
/// The selected one fills with its section colour.
class _GuideAction extends StatelessWidget {
  const _GuideAction({
    required this.circleKey,
    required this.icon,
    required this.label,
    required this.detail,
    required this.tint,
    required this.selected,
    required this.onTap,
  });

  final GlobalKey circleKey;
  final IconData icon;
  final String label;
  final String detail;
  final AppTint tint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $detail',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              key: circleKey,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: selected ? tint.ink : tint.bg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 28,
                color: selected ? palette.surface : tint.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: palette.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}

/// The open section: a pastel card holding a grid of icon tiles that pop in
/// one after another, plus the full sentence of the tile in focus.
class _SectionTiles extends StatelessWidget {
  const _SectionTiles({
    super.key,
    required this.section,
    required this.guide,
    required this.items,
    required this.tint,
    required this.progress,
    required this.detail,
    required this.packed,
    required this.onTap,
    required this.onLongPress,
    required this.onReset,
  });

  final _Section section;
  final HazardGuide guide;
  final List<String> items;
  final AppTint tint;

  /// Bloom progress, 0 → 1; drives each tile's staggered pop.
  final double progress;
  final int? detail;
  final Set<String> packed;
  final ValueChanged<int> onTap;
  final ValueChanged<int> onLongPress;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final isKit = section == _Section.kit;
    final done = packed.length;
    final total = items.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(tint.bg, palette.surface),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(4, 0, isKit ? 0 : 4, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isKit
                        ? (done == total && total > 0
                              ? 'All packed. Kit ready.'
                              : '$done of $total packed')
                        : 'Tap a tile for details',
                    textAlign: isKit ? TextAlign.start : TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isKit ? FontWeight.w700 : FontWeight.w500,
                      color: isKit ? palette.ink : palette.inkSoft,
                    ),
                  ),
                ),
                if (isKit && done > 0)
                  SizedBox(
                    height: 32,
                    child: TextButton(
                      onPressed: onReset,
                      style: TextButton.styleFrom(
                        foregroundColor: tint.ink,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text('Reset'),
                    ),
                  ),
              ],
            ),
          ),
          if (isKit)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : done / total,
                  minHeight: 6,
                  color: tint.ink,
                  backgroundColor: palette.surface,
                ),
              ),
            ),
          // Three per row; a short last row is centred, not left-hugging.
          LayoutBuilder(
            builder: (context, box) {
              const gap = 10.0;
              final tileWidth = ((box.maxWidth - gap * 2) / 3).floorToDouble();
              return Wrap(
                alignment: WrapAlignment.center,
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < items.length; i++)
                    SizedBox(
                      width: tileWidth,
                      height: 108,
                      child: Builder(
                        builder: (_) {
                          // Each tile pops a beat after the one before it.
                          final start = math.min(0.3 + i * 0.06, 0.7);
                          final t = Interval(
                            start,
                            math.min(start + 0.35, 1),
                            curve: Curves.easeOutBack,
                          ).transform(progress);
                          return Opacity(
                            opacity: t.clamp(0.0, 1.0),
                            child: Transform.scale(
                              scale: 0.6 + 0.4 * t,
                              child: _ItemTile(
                                item: items[i],
                                tint: tint,
                                focused: detail == i,
                                packed: isKit
                                    ? packed.contains(items[i])
                                    : null,
                                onTap: () => onTap(i),
                                onLongPress: () => onLongPress(i),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: detail == null || detail! >= items.length
                ? const SizedBox(width: double.infinity)
                : Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          visualFor(items[detail!]).icon,
                          size: 22,
                          color: tint.ink,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            items[detail!],
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.4,
                              color: palette.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (isKit)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Tap to pack · hold for details · saved on this phone',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: palette.inkSoft),
              ),
            ),
        ],
      ),
    );
  }
}

/// One guide item as a tile: icon on top, a 2–4 word label below. The full
/// sentence is its accessible label and appears on tap.
class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.item,
    required this.tint,
    required this.focused,
    required this.packed,
    required this.onTap,
    required this.onLongPress,
  });

  final String item;
  final AppTint tint;
  final bool focused;

  /// Null for do/avoid tiles; true/false for kit tiles.
  final bool? packed;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final visual = visualFor(item);
    final isPacked = packed ?? false;

    return Semantics(
      button: true,
      checked: packed,
      label: item,
      excludeSemantics: true,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: focused || isPacked ? tint.ink : Colors.transparent,
                width: 2,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isPacked ? tint.ink : tint.bg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          visual.icon,
                          size: 23,
                          color: isPacked ? palette.surface : tint.ink,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        visual.short,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: palette.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isPacked)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: tint.ink,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.guide});

  final HazardGuide guide;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            HazardPhoto(
              guide: guide,
              iconSize: 48,
              iconAlignment: Alignment.topRight,
              iconPadding: const EdgeInsets.all(18),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.4, 1],
                  colors: [
                    Colors.transparent,
                    AppColors.heroNavy.withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SeverityPill(guide: guide, onImage: true),
                  const Spacer(),
                  Text(
                    guide.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    guide.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.82),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Quick tip ───────────────────────────────────────────────────────────────

class _QuickTip extends StatelessWidget {
  const _QuickTip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.disc,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.lightbulb_rounded,
              color: palette.discIcon,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Remember this',
                  style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
