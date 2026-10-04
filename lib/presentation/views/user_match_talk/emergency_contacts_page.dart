import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/emergency_contact/nearby_contacts_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// An interactive emergency directory allowing one-tap calling with an accordion layout.
class EmergencyContactsPage extends StatefulWidget {
  const EmergencyContactsPage({super.key});

  @override
  State<EmergencyContactsPage> createState() => _EmergencyContactsPageState();
}

class _EmergencyContactsPageState extends State<EmergencyContactsPage> {
  final _searchController = TextEditingController();

  // Accordion active section: 'nearby', 'hotlines', 'personal', or null
  bool _nearbyExpanded = true;
  bool _hotlinesExpanded = false;
  bool _personalExpanded = false;
  bool _showAllNearby = false;

  static const List<_Hotline> _hotlines = [
    _Hotline(
      name: 'Bomba (Fire & Rescue)',
      number: '994',
      detail: 'Fire, SAR & Flood Rescue',
      icon: Icons.local_fire_department_rounded,
      badgeColor: Color(0xFFEF4444),
    ),
    _Hotline(
      name: 'MERS 999 (Police / Ambulance)',
      number: '999',
      detail: 'General National Emergency',
      icon: Icons.emergency_rounded,
      badgeColor: Color(0xFF3B82F6),
    ),
    _Hotline(
      name: 'APM Civil Defence',
      number: '991',
      detail: 'Civil Defence & Evacuation',
      icon: Icons.shield_rounded,
      badgeColor: Color(0xFFF59E0B),
    ),
    _Hotline(
      name: 'NADMA Disaster Command',
      number: '1-800-88-2987',
      detail: 'National Disaster Hotline',
      icon: Icons.broadcast_on_personal_rounded,
      badgeColor: Color(0xFF8B5CF6),
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NearbyContactsCubit>().loadNearby();
      // Load the user's personal emergency contacts (Personal SOS Contacts).
      context.read<EmergencyContactsCubit>().loadContacts();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _call(String number) async {
    final messenger = ScaffoldMessenger.of(context);
    final sanitized = number.replaceAll(RegExp(r'[^0-9+]'), '');
    final ok = await launchUrl(Uri.parse('tel:$sanitized'));
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not start a call to $number.')),
      );
    }
  }

  IconData _categoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'hospital':
        return Icons.local_hospital_rounded;
      case 'fire & rescue':
        return Icons.local_fire_department_rounded;
      case 'police':
        return Icons.local_police_rounded;
      case 'disaster relief':
        return Icons.volunteer_activism_rounded;
      default:
        return Icons.local_phone_rounded;
    }
  }

  String _nearbySubtitle(NearbyContact c) {
    final dist = c.distanceKm != null
        ? ' • ${c.distanceKm!.toStringAsFixed(1)} km'
        : '';
    return '${c.category} • ${c.place}$dist';
  }

  void _expandNearby() {
    setState(() {
      _nearbyExpanded = true;
      _hotlinesExpanded = false;
      _personalExpanded = false;
    });
  }

  void _expandHotlines() {
    setState(() {
      _hotlinesExpanded = !_hotlinesExpanded;
      if (_hotlinesExpanded) {
        _nearbyExpanded = false;
        _personalExpanded = false;
      }
    });
  }

  void _expandPersonal() {
    setState(() {
      _personalExpanded = !_personalExpanded;
      if (_personalExpanded) {
        _nearbyExpanded = false;
        _hotlinesExpanded = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final personal = context.watch<EmergencyContactsCubit>().state.contacts;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text('Emergency Contacts'),
        elevation: 0,
        leading: GestureDetector(
          child: Icon(Icons.chevron_left),
          onTap: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: BlocBuilder<NearbyContactsCubit, NearbyContactsState>(
          builder: (context, state) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // ── 1. Nearby Public Services (With Search Bar) ──
                _accordionHeader(
                  palette: palette,
                  title: 'Nearby Public Services',
                  badge: '${state.contacts.length}',
                  icon: Icons.location_city_rounded,
                  expanded: _nearbyExpanded,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _nearbyExpanded = !_nearbyExpanded;
                      if (_nearbyExpanded) {
                        _hotlinesExpanded = false;
                        _personalExpanded = false;
                      }
                    });
                  },
                ),
                if (_nearbyExpanded) ...[
                  const SizedBox(height: 8),
                  // Location Search input
                  TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onTap: _expandNearby,
                    onSubmitted: (v) {
                      _expandNearby();
                      context.read<NearbyContactsCubit>().searchPlace(v);
                    },
                    decoration: InputDecoration(
                      hintText: 'Search service area (e.g. Klang, Kuantan)…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: IconButton(
                        tooltip: 'Use my location',
                        icon: const Icon(Icons.my_location_rounded, size: 20),
                        onPressed: () {
                          _searchController.clear();
                          _expandNearby();
                          context.read<NearbyContactsCubit>().loadNearby();
                        },
                      ),
                      filled: true,
                      fillColor: cs.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: palette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: palette.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (state.isLoading && state.contacts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.contacts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        state.query.isEmpty
                            ? 'No nearby public services found in this range.'
                            : 'No services found matching "${state.query}".',
                        style: TextStyle(color: palette.inkSoft, fontSize: 13),
                      ),
                    )
                  else ...[
                    for (final c
                        in (_showAllNearby
                            ? state.contacts
                            : state.contacts.take(6)))
                      _CallTile(
                        palette: palette,
                        leadingIcon: _categoryIcon(c.category),
                        title: c.name,
                        subtitle: _nearbySubtitle(c),
                        onTap: () => _call(c.phoneNumber),
                      ),
                    if (state.contacts.length > 6)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 4),
                        child: Center(
                          child: TextButton.icon(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => _showAllNearby = !_showAllNearby);
                            },
                            icon: Icon(
                              _showAllNearby
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: palette.accent,
                            ),
                            label: Text(
                              _showAllNearby
                                  ? 'Show Less'
                                  : 'View More (+${state.contacts.length - 6} services)',
                              style: TextStyle(
                                color: palette.accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              backgroundColor: palette.accentSoft.withValues(
                                alpha: 0.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ],

                const SizedBox(height: 14),

                // ── 2. National Hotlines (24/7) ──
                _accordionHeader(
                  palette: palette,
                  title: 'National Hotlines (24/7)',
                  badge: 'Official',
                  icon: Icons.phone_in_talk_rounded,
                  expanded: _hotlinesExpanded,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _expandHotlines();
                  },
                ),
                if (_hotlinesExpanded) ...[
                  const SizedBox(height: 8),
                  for (final line in _hotlines)
                    _CallTile(
                      palette: palette,
                      leadingIcon: line.icon,
                      badgeColor: line.badgeColor,
                      title: line.name,
                      subtitle: '${line.detail} • ${line.number}',
                      onTap: () => _call(line.number),
                    ),
                ],

                const SizedBox(height: 14),

                // ── 3. Personal SOS Contacts ──
                _accordionHeader(
                  palette: palette,
                  title: 'Personal SOS Contacts',
                  badge: '${personal.length}',
                  icon: Icons.people_alt_rounded,
                  expanded: _personalExpanded,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _expandPersonal();
                  },
                ),
                if (_personalExpanded) ...[
                  const SizedBox(height: 8),
                  if (personal.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: palette.inkSoft,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'No personal emergency contacts added yet. Add them in Profile.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: palette.inkSoft,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final EmergencyContact c in personal)
                      _CallTile(
                        palette: palette,
                        leadingText: c.name.isNotEmpty
                            ? c.name.characters.first.toUpperCase()
                            : '?',
                        title: c.name,
                        subtitle: '${c.relationship} • ${c.phoneNumber}',
                        onTap: () => _call(c.phoneNumber),
                      ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _accordionHeader({
    required HomePalette palette,
    required String title,
    required String badge,
    required IconData icon,
    required bool expanded,
    required VoidCallback onTap,
  }) => Material(
    color: palette.surface,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: expanded
                ? palette.accent.withValues(alpha: 0.4)
                : palette.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: expanded ? palette.accent : palette.inkSoft,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: palette.ink,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: palette.accentSoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: palette.accent,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: palette.inkSoft,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Hotline {
  const _Hotline({
    required this.name,
    required this.number,
    required this.detail,
    required this.icon,
    required this.badgeColor,
  });
  final String name;
  final String number;
  final String detail;
  final IconData icon;
  final Color badgeColor;
}

class _CallTile extends StatelessWidget {
  const _CallTile({
    required this.palette,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.leadingText,
    this.leadingIcon,
    this.badgeColor,
  });

  final HomePalette palette;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? leadingText;
  final IconData? leadingIcon;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final iconBg = badgeColor != null
        ? badgeColor!.withValues(alpha: 0.12)
        : palette.accentSoft;
    final iconFg = badgeColor ?? palette.accent;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: ListTile(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: CircleAvatar(
          backgroundColor: iconBg,
          foregroundColor: iconFg,
          child: leadingIcon != null
              ? Icon(leadingIcon, color: iconFg, size: 20)
              : Text(
                  leadingText ?? '?',
                  style: TextStyle(fontWeight: FontWeight.w800, color: iconFg),
                ),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: palette.ink,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(color: palette.inkSoft, fontSize: 12),
        ),
        trailing: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF22C55E).withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.call_rounded,
            color: Color(0xFF16A34A),
            size: 18,
          ),
        ),
      ),
    );
  }
}
