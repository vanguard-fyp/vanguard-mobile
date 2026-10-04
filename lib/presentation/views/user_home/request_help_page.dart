import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/assistance_request.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/emergency_request_cubit.dart';

enum _MediaChoice { galleryImage, cameraImage, galleryVideo }

/// Full-screen page for submitting an emergency assistance request and
/// tracking previously submitted requests.
///
/// Tab 0 — "New Request": the inline request form (no modal sheet).
/// Tab 1 — "My Requests": a live list of the citizen's past SOS submissions
///           with status badges, pull-to-refresh, and a retry on network error.
class RequestHelpPage extends StatefulWidget {
  const RequestHelpPage({super.key});

  @override
  State<RequestHelpPage> createState() => _RequestHelpPageState();
}

class _RequestHelpPageState extends State<RequestHelpPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _reporterContact() {
    final user = context.read<AuthCubit>().state.user;
    final phone = user?.phone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return user?.email ?? 'anonymous';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return BlocProvider(
      create: (_) =>
          EmergencyRequestCubit(IncidentService(), MediaUploadService()),
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: palette.background,
          elevation: 0,
          title: Text(
            'Request Help',
            style: TextStyle(fontWeight: FontWeight.w800, color: palette.ink),
          ),
          leading: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Icon(Icons.chevron_left, color: palette.ink),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.border),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: palette.inkSoft,
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  tabs: const [
                    Tab(text: 'New Request'),
                    Tab(text: 'My Requests'),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _NewRequestTab(
              reporterContact: _reporterContact(),
              onSubmitted: () => _tabController.animateTo(1),
            ),
            _MyRequestsTab(reporterContact: _reporterContact()),
          ],
        ),
      ),
    );
  }
}

// ─── Tab 0: New Request form ──────────────────────────────────────────────────

class _NewRequestTab extends StatefulWidget {
  const _NewRequestTab({
    required this.reporterContact,
    required this.onSubmitted,
  });

  final String reporterContact;
  final VoidCallback onSubmitted;

  static const _requestTypes = <({String label, IconData icon})>[
    (label: 'Rescue', icon: Icons.sos_rounded),
    (label: 'Medical Assistance', icon: Icons.medical_services_rounded),
    (label: 'Other', icon: Icons.help_outline_rounded),
  ];

  static const _disasterTypes = <String>[
    'Flood',
    'Flash Flood',
    'Landslide',
    'Severe Storm',
    'Forest Fire',
  ];

  static const _affectedRanges = <({String label, int count})>[
    (label: '1', count: 1),
    (label: '2 – 5', count: 3),
    (label: '6 – 20', count: 12),
    (label: '21 – 50', count: 35),
    (label: '50+', count: 75),
  ];

  @override
  State<_NewRequestTab> createState() => _NewRequestTabState();
}

class _NewRequestTabState extends State<_NewRequestTab>
    with AutomaticKeepAliveClientMixin {
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  final _search = NominatimSearchService();
  Timer? _searchDebounce;
  List<PlaceSuggestion> _suggestions = const [];
  bool _searching = false;
  bool _submitAttempted = false;
  bool _fetchingLocation = false;
  int _selectedRangeIndex = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  void _onLocationChanged(String value) {
    final cubit = context.read<EmergencyRequestCubit>();
    cubit.setLocation(
      lat: cubit.state.lat ?? 0,
      lng: cubit.state.lng ?? 0,
      name: value,
    );
    _searchDebounce?.cancel();
    final q = value.trim();
    if (q.length < 3) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final results = await _search.search(q);
        if (!mounted) return;
        setState(() {
          _suggestions = results;
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _suggestions = const [];
          _searching = false;
        });
      }
    });
  }

  void _selectSuggestion(PlaceSuggestion s) {
    _searchDebounce?.cancel();
    _locationController.text = s.primary;
    context.read<EmergencyRequestCubit>().setLocation(
      lat: s.location.latitude,
      lng: s.location.longitude,
      name: s.primary,
    );
    setState(() => _suggestions = const []);
  }

  Future<void> _useMyLocation() async {
    setState(() => _fetchingLocation = true);
    final cubit = context.read<EmergencyRequestCubit>();
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );
      if (!mounted) return;
      String name = 'Current Location';
      try {
        final marks = await Geocoding().placemarkFromCoordinates(
          pos.latitude,
          pos.longitude,
        );
        if (marks.isNotEmpty) {
          final p = marks.first;
          final parts = <String>[
            if ((p.subLocality ?? '').isNotEmpty) p.subLocality!,
            if ((p.locality ?? '').isNotEmpty) p.locality!,
            if ((p.administrativeArea ?? '').isNotEmpty) p.administrativeArea!,
          ];
          if (parts.isNotEmpty) name = parts.toSet().join(', ');
        }
      } catch (_) {}
      if (!mounted) return;
      _locationController.text = name;
      cubit.setLocation(lat: pos.latitude, lng: pos.longitude, name: name);
    } catch (_) {
      if (mounted) {
        _locationController.text = 'Shah Alam, Selangor';
        cubit.setLocation(
          lat: 3.0738,
          lng: 101.5183,
          name: 'Shah Alam, Selangor',
        );
      }
    } finally {
      if (mounted) setState(() => _fetchingLocation = false);
    }
  }

  Future<void> _pickMedia() async {
    final cubit = context.read<EmergencyRequestCubit>();
    final source = await showModalBottomSheet<_MediaChoice>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Photo from gallery'),
              onTap: () => Navigator.pop(ctx, _MediaChoice.galleryImage),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, _MediaChoice.cameraImage),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_rounded),
              title: const Text('Video from gallery'),
              onTap: () => Navigator.pop(ctx, _MediaChoice.galleryVideo),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    final XFile? file = switch (source) {
      _MediaChoice.galleryImage =>
        await picker.pickImage(source: ImageSource.gallery),
      _MediaChoice.cameraImage =>
        await picker.pickImage(source: ImageSource.camera),
      _MediaChoice.galleryVideo =>
        await picker.pickVideo(source: ImageSource.gallery),
    };
    if (file != null) cubit.addMedia(file);
  }

  Future<void> _submit() async {
    setState(() => _submitAttempted = true);
    final cubit = context.read<EmergencyRequestCubit>();
    if (!cubit.state.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Describe what help you need and set your location.'),
        ),
      );
      return;
    }
    await cubit.submit(widget.reporterContact);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = HomePalette.of(context);

    return BlocListener<EmergencyRequestCubit, EmergencyRequestState>(
      listenWhen: (p, c) =>
          p.submittedReference != c.submittedReference || p.error != c.error,
      listener: (context, state) {
        if (state.submittedReference != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Emergency request sent — #${state.submittedReference}. '
                'Responders have been notified.',
              ),
              backgroundColor: const Color(0xFF16A34A),
            ),
          );
          // Clear the form and switch to My Requests tab.
          _descriptionController.clear();
          _locationController.clear();
          setState(() {
            _submitAttempted = false;
            _selectedRangeIndex = 0;
          });
          context.read<EmergencyRequestCubit>().reset();
          widget.onSubmitted();
        } else if (state.error != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.error!),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
        }
      },
      child: BlocBuilder<EmergencyRequestCubit, EmergencyRequestState>(
        builder: (context, state) {
          final busy = state.isUploading || state.isSubmitting;
          return Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                children: [
                  // ── Emergency banner ────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.dangerSurfaceLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.dangerBorderLight),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: AppColors.dangerStrong,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'This sends a request to emergency responders. '
                            'For life-threatening emergencies, also call 999.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.dangerText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Request type ────────────────────────────────────────
                  _sectionLabel('What help do you need?', palette),
                  const SizedBox(height: 10),
                  _buildRequestTypes(context, state, palette),
                  const SizedBox(height: 20),

                  // ── Related hazard (optional) ───────────────────────────
                  _sectionLabel('Related hazard (optional)', palette),
                  const SizedBox(height: 10),
                  _buildDisasterTypes(context, state, palette),
                  const SizedBox(height: 20),

                  // ── Description ─────────────────────────────────────────
                  _sectionLabel('Describe the emergency *', palette),
                  const SizedBox(height: 8),
                  _buildDescription(context, state, palette),
                  const SizedBox(height: 20),

                  // ── Location ────────────────────────────────────────────
                  _sectionLabel('Your location *', palette),
                  const SizedBox(height: 8),
                  _buildLocation(context, state, palette),
                  const SizedBox(height: 20),

                  // ── People affected ─────────────────────────────────────
                  _sectionLabel('People needing help', palette),
                  const SizedBox(height: 8),
                  _buildAffected(context, state, palette),
                  const SizedBox(height: 20),

                  // ── Media ───────────────────────────────────────────────
                  _sectionLabel('Photo (optional)', palette),
                  const SizedBox(height: 8),
                  _buildMedia(context, state, palette),
                  const SizedBox(height: 20),
                ],
              ),

              // ── Sticky submit button ─────────────────────────────────────
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    16 + MediaQuery.of(context).viewPadding.bottom,
                  ),
                  decoration: BoxDecoration(
                    color: palette.background,
                    border: Border(top: BorderSide(color: palette.border)),
                  ),
                  child: FilledButton.icon(
                    onPressed: busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      minimumSize: const Size(double.infinity, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      busy ? 'Sending…' : 'Send Emergency Request',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Form section helpers ─────────────────────────────────────────────────

  Widget _sectionLabel(String text, HomePalette palette) {
    final isRequired = text.endsWith(' *');
    final base = isRequired ? text.substring(0, text.length - 2) : text;
    if (!isRequired) {
      return Text(
        text,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: palette.ink,
        ),
      );
    }
    return RichText(
      text: TextSpan(
        text: base,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: palette.ink,
        ),
        children: const [
          TextSpan(
            text: ' *',
            style: TextStyle(
              color: Color(0xFFDC2626),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestTypes(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in _NewRequestTab._requestTypes)
          ChoiceChip(
            avatar: Icon(
              t.icon,
              size: 16,
              color: state.requestType == t.label
                  ? Colors.white
                  : palette.inkSoft,
            ),
            label: Text(t.label),
            selected: state.requestType == t.label,
            onSelected: (_) => cubit.setRequestType(t.label),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: state.requestType == t.label ? Colors.white : palette.ink,
            ),
            selectedColor: const Color(0xFFDC2626),
            backgroundColor: palette.surfaceAlt,
            side: BorderSide(color: palette.border),
            showCheckmark: false,
          ),
      ],
    );
  }

  Widget _buildDisasterTypes(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in _NewRequestTab._disasterTypes)
          ChoiceChip(
            label: Text(type),
            selected: state.disasterType == type,
            onSelected: (sel) => cubit.setDisasterType(sel ? type : null),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: state.disasterType == type ? Colors.white : palette.ink,
            ),
            selectedColor: palette.accent,
            backgroundColor: palette.surfaceAlt,
            side: BorderSide(color: palette.border),
            showCheckmark: false,
          ),
      ],
    );
  }

  Widget _buildDescription(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    final showError = _submitAttempted && state.description.trim().isEmpty;
    return TextField(
      controller: _descriptionController,
      maxLength: 500,
      maxLines: 3,
      onChanged: cubit.setDescription,
      style: TextStyle(color: palette.ink),
      decoration: InputDecoration(
        hintText: 'Who needs help and why? e.g. "4 people trapped on a rooftop, water rising."',
        filled: true,
        fillColor: palette.surfaceAlt,
        counterText: '${state.description.length}/500',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.border),
        ),
        errorText: showError ? 'Please describe the emergency.' : null,
      ),
    );
  }

  Widget _buildLocation(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final hasCoords = state.lat != null && state.lng != null && state.lat != 0;
    final showError =
        _submitAttempted && !hasCoords && state.locationName.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _locationController,
          maxLength: 200,
          style: TextStyle(color: palette.ink),
          onChanged: _onLocationChanged,
          decoration: InputDecoration(
            hintText: 'Enter location or tap locate icon',
            filled: true,
            fillColor: palette.surfaceAlt,
            counterText: '',
            prefixIcon: Icon(
              Icons.place_rounded,
              size: 20,
              color: hasCoords ? const Color(0xFFDC2626) : palette.inkSoft,
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_searching)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  icon: _fetchingLocation
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          hasCoords
                              ? Icons.my_location_rounded
                              : Icons.location_searching_rounded,
                          color: hasCoords
                              ? const Color(0xFFDC2626)
                              : palette.accent,
                          size: 20,
                        ),
                  tooltip: 'Target current location',
                  onPressed: _fetchingLocation ? null : _useMyLocation,
                ),
              ],
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: showError ? const Color(0xFFDC2626) : palette.border,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: showError ? const Color(0xFFDC2626) : palette.border,
              ),
            ),
          ),
        ),
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: palette.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              children: [
                for (final s in _suggestions)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: palette.accent,
                    ),
                    title: Text(
                      s.primary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: s.secondary.isEmpty
                        ? null
                        : Text(
                            s.secondary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.inkSoft,
                            ),
                          ),
                    onTap: () => _selectSuggestion(s),
                  ),
              ],
            ),
          ),
        ],
        if (showError) ...[
          const SizedBox(height: 6),
          const Text(
            'A location is required.',
            style: TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
          ),
        ],
      ],
    );
  }

  Widget _buildAffected(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < _NewRequestTab._affectedRanges.length; i++)
          ChoiceChip(
            label: Text(_NewRequestTab._affectedRanges[i].label),
            selected: _selectedRangeIndex == i,
            onSelected: (_) {
              setState(() => _selectedRangeIndex = i);
              cubit.setPeopleAffected(_NewRequestTab._affectedRanges[i].count);
            },
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _selectedRangeIndex == i ? Colors.white : palette.ink,
            ),
            selectedColor: palette.accent,
            backgroundColor: palette.surfaceAlt,
            side: BorderSide(color: palette.border),
            showCheckmark: false,
          ),
      ],
    );
  }

  Widget _buildMedia(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    final canAddMore = state.mediaFiles.length < 5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 84,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (canAddMore)
                _AddMediaTile(onTap: _pickMedia, palette: palette),
              for (var i = 0; i < state.mediaFiles.length; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: _MediaThumb(
                    file: state.mediaFiles[i],
                    onRemove: () => cubit.removeMedia(i),
                    palette: palette,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddMediaTile extends StatelessWidget {
  const _AddMediaTile({required this.onTap, required this.palette});

  final VoidCallback onTap;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          color: palette.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_rounded, color: const Color(0xFFDC2626), size: 22),
            const SizedBox(height: 4),
            Text(
              'Add Photo',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: palette.inkSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaThumb extends StatelessWidget {
  const _MediaThumb({
    required this.file,
    required this.onRemove,
    required this.palette,
  });

  final XFile file;
  final VoidCallback onRemove;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: palette.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.file(
            File(file.path),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => Center(
              child: Icon(
                Icons.image_rounded,
                color: palette.inkSoft,
                size: 28,
              ),
            ),
          ),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: InkWell(
            onTap: onRemove,
            customBorder: const CircleBorder(),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: palette.surface.withValues(alpha: 0.9),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close_rounded, size: 14, color: palette.ink),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Tab 1: My Requests list ──────────────────────────────────────────────────

class _MyRequestsTab extends StatefulWidget {
  const _MyRequestsTab({required this.reporterContact});
  final String reporterContact;

  @override
  State<_MyRequestsTab> createState() => _MyRequestsTabState();
}

class _MyRequestsTabState extends State<_MyRequestsTab>
    with AutomaticKeepAliveClientMixin {
  late Future<List<AssistanceRequest>> _future;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      _future = IncidentService().fetchMyAssistanceRequests(
        widget.reporterContact,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = HomePalette.of(context);

    return RefreshIndicator(
      onRefresh: () async => _load(),
      child: FutureBuilder<List<AssistanceRequest>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final requests = snap.data ?? const [];

          if (requests.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(32),
              children: [
                const SizedBox(height: 40),
                Icon(Icons.assignment_turned_in_outlined, size: 64, color: palette.inkSoft.withValues(alpha: 0.5)),
                const SizedBox(height: 16),
                Text(
                  'No Requests Submitted Yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'When you submit an emergency assistance request, it will appear here with live tracking from dispatch to resolution.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: palette.inkSoft,
                    height: 1.45,
                  ),
                ),
              ],
            );
          }

          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            itemCount: requests.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) =>
                _RequestCard(request: requests[i], palette: palette),
          );
        },
      ),
    );
  }
}

// ─── Single request card ──────────────────────────────────────────────────────

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.palette});

  final AssistanceRequest request;
  final HomePalette palette;

  static const _statusColor = <String, Color>{
    'Pending': Color(0xFFF59E0B),
    'Acknowledged': Color(0xFF3B82F6),
    'Dispatched': Color(0xFF8B5CF6),
    'Resolved': Color(0xFF16A34A),
    'Cancelled': Color(0xFF9CA3AF),
  };

  static const _statusIcon = <String, IconData>{
    'Pending': Icons.hourglass_empty_rounded,
    'Acknowledged': Icons.visibility_rounded,
    'Dispatched': Icons.local_shipping_rounded,
    'Resolved': Icons.check_circle_rounded,
    'Cancelled': Icons.cancel_rounded,
  };

  static const _typeIcon = <String, IconData>{
    'Rescue': Icons.volunteer_activism_rounded,
    'Medical Assistance': Icons.medical_services_rounded,
    'Other': Icons.help_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor[request.status] ?? const Color(0xFFF59E0B);
    final statusIcon =
        _statusIcon[request.status] ?? Icons.hourglass_empty_rounded;
    final typeIcon = _typeIcon[request.requestType] ?? Icons.volunteer_activism_rounded;

    final displayId = request.displayId ?? request.id;
    final dateStr = request.createdAt != null
        ? _formatDate(request.createdAt!)
        : '';

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.selectionClick();
          _showDetail(context);
        },
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row: Type icon + title + Status badge
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        typeIcon,
                        color: const Color(0xFFEA580C),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            request.requestType,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: palette.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text(
                                displayId,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: palette.inkSoft,
                                ),
                              ),
                              if (dateStr.isNotEmpty) ...[
                                Text(
                                  ' · $dateStr',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.inkSoft,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: statusColor.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 12, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            request.status,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Description
                Text(
                  request.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.ink,
                    height: 1.4,
                  ),
                ),

                const SizedBox(height: 10),

                // Meta row: Location & People
                Row(
                  children: [
                    Icon(
                      Icons.place_rounded,
                      size: 14,
                      color: palette.inkSoft,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        request.location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.inkSoft,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: palette.surfaceAlt,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.people_rounded, size: 12, color: palette.inkSoft),
                          const SizedBox(width: 4),
                          Text(
                            '${request.peopleAffected}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: palette.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Attached media preview if present
                if (request.mediaUrls.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 52,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: request.mediaUrls.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final url = request.mediaUrls[i];
                        final isNetwork = url.startsWith('http');
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: isNetwork
                              ? Image.network(
                                  url,
                                  width: 52,
                                  height: 52,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 52,
                                    height: 52,
                                    color: palette.surfaceAlt,
                                    child: const Icon(Icons.broken_image_rounded, size: 18),
                                  ),
                                )
                              : Image.file(
                                  File(url),
                                  width: 52,
                                  height: 52,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 52,
                                    height: 52,
                                    color: palette.surfaceAlt,
                                    child: const Icon(Icons.image_rounded, size: 18),
                                  ),
                                ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _RequestDetailSheet(request: request, palette: palette),
    );
  }

  static String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

// ─── Request detail bottom sheet ──────────────────────────────────────────────

class _RequestDetailSheet extends StatelessWidget {
  const _RequestDetailSheet({required this.request, required this.palette});

  final AssistanceRequest request;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    final statusColor =
        _RequestCard._statusColor[request.status] ?? const Color(0xFFF59E0B);

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      maxChildSize: 0.9,
      minChildSize: 0.4,
      expand: false,
      builder: (_, controller) {
        return Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: palette.inkSoft.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      request.requestType,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      request.status,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Status progress tracker
              _StatusTracker(currentStatus: request.status, palette: palette),
              const SizedBox(height: 20),

              _row(
                Icons.tag_rounded,
                'Reference',
                request.displayId ?? request.id,
                palette,
              ),
              if (request.disasterType != null)
                _row(
                  Icons.warning_amber_rounded,
                  'Hazard',
                  request.disasterType!,
                  palette,
                ),
              _row(Icons.place_rounded, 'Location', request.location, palette),
              _row(
                Icons.people_rounded,
                'People affected',
                '${request.peopleAffected}',
                palette,
              ),
              if (request.createdAt != null)
                _row(
                  Icons.schedule_rounded,
                  'Submitted',
                  _RequestCard._formatDate(request.createdAt!),
                  palette,
                ),
              const SizedBox(height: 12),
              Text(
                'Description',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette.inkSoft,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  request.description,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: palette.ink,
                    height: 1.45,
                  ),
                ),
              ),

              // Attached Photos Gallery in detail sheet
              if (request.mediaUrls.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Attached Evidence / Photos (${request.mediaUrls.length})',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.inkSoft,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 110,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: request.mediaUrls.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final url = request.mediaUrls[i];
                      final isNetwork = url.startsWith('http');
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: isNetwork
                            ? Image.network(
                                url,
                                width: 110,
                                height: 110,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 110,
                                  height: 110,
                                  color: palette.surfaceAlt,
                                  child: const Icon(Icons.broken_image_rounded),
                                ),
                              )
                            : Image.file(
                                File(url),
                                width: 110,
                                height: 110,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 110,
                                  height: 110,
                                  color: palette.surfaceAlt,
                                  child: const Icon(Icons.image_rounded),
                                ),
                              ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _row(IconData icon, String label, String value, HomePalette palette) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: palette.inkSoft),
          const SizedBox(width: 8),
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: palette.inkSoft),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusTracker extends StatelessWidget {
  const _StatusTracker({required this.currentStatus, required this.palette});

  final String currentStatus;
  final HomePalette palette;

  static const _steps = ['Pending', 'Acknowledged', 'Dispatched', 'Resolved'];

  @override
  Widget build(BuildContext context) {
    final currentIndex = _steps.indexOf(currentStatus);
    final activeIndex = currentIndex >= 0 ? currentIndex : 0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _steps.length; i++) ...[
            Expanded(
              child: Column(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= activeIndex
                          ? (i == activeIndex ? const Color(0xFF2563EB) : const Color(0xFF16A34A))
                          : palette.border,
                    ),
                    child: i < activeIndex
                        ? const Icon(Icons.check_rounded, color: Colors.white, size: 14)
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: i <= activeIndex ? Colors.white : palette.inkSoft,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _steps[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: i == activeIndex ? FontWeight.w800 : FontWeight.w500,
                      color: i <= activeIndex ? palette.ink : palette.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
            if (i < _steps.length - 1)
              Container(
                width: 16,
                height: 2,
                color: i < activeIndex ? const Color(0xFF16A34A) : palette.border,
              ),
          ],
        ],
      ),
    );
  }
}

