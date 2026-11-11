import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/assistance_request.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/emergency_request_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/pending_reports_cubit.dart';
import 'package:vanguard_mobile/domain/iot/sos_relay_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/home/sos_relay_status_card.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

enum _MediaChoice { galleryImage, cameraImage, galleryVideo }

/// Keep emergency rescue/medical requests separate from hazard incident reports.
class RequestHelpPage extends StatefulWidget {
  const RequestHelpPage({super.key});

  @override
  State<RequestHelpPage> createState() => _RequestHelpPageState();
}

class _RequestHelpPageState extends State<RequestHelpPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _requestRevision = 0;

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
      create: (_) => EmergencyRequestCubit(
        IncidentService(),
        MediaUploadService(),
        onQueued: () => context.read<PendingReportsCubit>().refresh(),
        onSavedOffline: (payload) =>
            context.read<SosRelayCubit>().relay(payload),
      ),
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: palette.background,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text(
            'Request help',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.chevron_left, color: palette.ink),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Container(
                height: 42,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(21),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: palette.primary,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: palette.inkSoft,
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  tabs: const [
                    Tab(text: 'New request'),
                    Tab(text: 'My requests'),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: Column(
          children: [
            const SosRelayStatusCard(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _NewRequestTab(
                    reporterContact: _reporterContact(),
                    onSubmitted: () {
                      setState(() => _requestRevision++);
                      _tabController.animateTo(1);
                    },
                  ),
                  _MyRequestsTab(
                    key: ValueKey(
                      '${context.watch<AuthCubit>().state.user?.id}:$_requestRevision',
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
    'Haze',
    'Earthquake',
    'Drought',
    'Other',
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
    cubit.clearLocation(value);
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
    final location = LocationService();
    try {
      final pos = await location.locateForSos();
      if (!mounted) return;
      // Never substitute a default place: responders would go to the wrong location.
      if (pos == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Couldn't get your GPS location. Turn on Location and move near a "
              'window or outdoors, then try again. Call 999 if you are in danger.',
            ),
          ),
        );
        return;
      }
      final name = await location.placeNameFor(pos);
      if (!mounted) return;
      _locationController.text = name;
      cubit.setLocation(lat: pos.latitude, lng: pos.longitude, name: name);
    } finally {
      if (mounted) setState(() => _fetchingLocation = false);
    }
  }

  Future<void> _pickMedia() async {
    final cubit = context.read<EmergencyRequestCubit>();
    final palette = HomePalette.of(context);
    Widget option(
      BuildContext ctx,
      IconData icon,
      String label,
      _MediaChoice c,
    ) => ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: palette.disc, shape: BoxShape.circle),
        child: Icon(icon, size: 20, color: palette.discIcon),
      ),
      title: Text(
        label,
        style: TextStyle(fontWeight: FontWeight.w600, color: palette.ink),
      ),
      onTap: () => Navigator.pop(ctx, c),
    );
    final source = await showModalBottomSheet<_MediaChoice>(
      context: context,
      showDragHandle: true,
      backgroundColor: palette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              option(
                ctx,
                Icons.photo_library_rounded,
                'Photo from gallery',
                _MediaChoice.galleryImage,
              ),
              option(
                ctx,
                Icons.photo_camera_rounded,
                'Take a photo',
                _MediaChoice.cameraImage,
              ),
              option(
                ctx,
                Icons.videocam_rounded,
                'Video from gallery',
                _MediaChoice.galleryVideo,
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    final XFile? file = switch (source) {
      _MediaChoice.galleryImage => await picker.pickImage(
        source: ImageSource.gallery,
      ),
      _MediaChoice.cameraImage => await picker.pickImage(
        source: ImageSource.camera,
      ),
      _MediaChoice.galleryVideo => await picker.pickVideo(
        source: ImageSource.gallery,
      ),
    };
    if (file != null) cubit.addMedia(file);
  }

  /// A typed place with no coordinates can't be picked from suggestions when
  /// offline, so the phone's own position goes with the typed name.
  Future<void> _addPhonePosition() async {
    final cubit = context.read<EmergencyRequestCubit>();
    setState(() => _fetchingLocation = true);
    final location = LocationService();
    try {
      final pos = await location.locateForSos();
      if (pos == null || !mounted) return;
      final typed = _locationController.text.trim();
      final name = typed.isNotEmpty ? typed : await location.placeNameFor(pos);
      if (!mounted) return;
      if (typed.isEmpty) _locationController.text = name;
      cubit.setLocation(lat: pos.latitude, lng: pos.longitude, name: name);
    } finally {
      if (mounted) setState(() => _fetchingLocation = false);
    }
  }

  Future<void> _submit() async {
    setState(() => _submitAttempted = true);
    final cubit = context.read<EmergencyRequestCubit>();
    if (cubit.state.description.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Describe what help you need.')),
      );
      return;
    }
    if (!cubit.state.isValid) await _addPhonePosition();
    if (!mounted) return;
    if (!cubit.state.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't get your GPS location. Turn on Location and move near a "
            'window or outdoors, then try again. Call 999 if you are in danger.',
          ),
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
          p.submittedReference != c.submittedReference ||
          p.queued != c.queued ||
          p.error != c.error,
      listener: (context, state) {
        if (state.submittedReference != null || state.queued) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                state.queued
                    ? 'No connection — your request is saved on this phone and will be sent automatically when you are back online. Call 999 if you are in danger now.'
                    : 'Emergency request sent — #${state.submittedReference}. '
                          '${state.submittedUnlinked ? "Your sign-in has expired, so it is not saved to your account; sign in again to track it." : "Your request is available to the response team."}',
              ),
              backgroundColor: state.queued ? null : AppColors.successGreen,
            ),
          );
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
              backgroundColor: AppColors.criticalBrick,
            ),
          );
        }
      },
      child: BlocBuilder<EmergencyRequestCubit, EmergencyRequestState>(
        builder: (context, state) {
          final busy =
              state.isUploading || state.isSubmitting || _fetchingLocation;
          return Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                children: [
                  _Call999Card(palette: palette),
                  const SizedBox(height: 20),

                  _sectionLabel('What help do you need?', palette),
                  const SizedBox(height: 10),
                  _buildRequestTypes(context, state, palette),
                  const SizedBox(height: 20),

                  _sectionLabel('Related hazard (optional)', palette),
                  const SizedBox(height: 10),
                  _buildDisasterTypes(context, state, palette),
                  const SizedBox(height: 20),

                  _sectionLabel('Describe the emergency *', palette),
                  const SizedBox(height: 8),
                  _buildDescription(context, state, palette),
                  const SizedBox(height: 20),

                  _sectionLabel('Your location *', palette),
                  const SizedBox(height: 8),
                  _buildLocation(context, state, palette),
                  const SizedBox(height: 20),

                  _sectionLabel('People needing help', palette),
                  const SizedBox(height: 8),
                  _buildAffected(context, state, palette),
                  const SizedBox(height: 20),

                  _sectionLabel('Photo (optional)', palette),
                  const SizedBox(height: 8),
                  _buildMedia(context, state, palette),
                  const SizedBox(height: 20),
                ],
              ),

              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    8,
                    20,
                    12 + MediaQuery.of(context).viewPadding.bottom,
                  ),
                  color: palette.background,
                  child: FilledButton.icon(
                    onPressed: busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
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
                      busy ? 'Sending…' : 'Send request',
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
    return Text.rich(
      TextSpan(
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
              color: AppColors.criticalBrick,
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
                  : palette.discIcon,
            ),
            label: Text(t.label),
            selected: state.requestType == t.label,
            onSelected: (_) => cubit.setRequestType(t.label),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: state.requestType == t.label ? Colors.white : palette.ink,
            ),
            selectedColor: palette.primary,
            backgroundColor: palette.surface,
            side: BorderSide.none,
            shape: const StadiumBorder(),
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
            selectedColor: palette.primary,
            backgroundColor: palette.surface,
            side: BorderSide.none,
            shape: const StadiumBorder(),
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
        hintStyle: TextStyle(color: palette.inkSoft.withValues(alpha: 0.8)),
        filled: true,
        fillColor: palette.surface,
        counterText: '${state.description.length}/500',
        counterStyle: TextStyle(color: palette.inkSoft),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.discIcon, width: 1.5),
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
            hintText: 'Search a place or use my location',
            hintStyle: TextStyle(color: palette.inkSoft.withValues(alpha: 0.8)),
            filled: true,
            fillColor: palette.surface,
            counterText: '',
            prefixIcon: Icon(
              Icons.place_rounded,
              size: 20,
              color: hasCoords ? palette.discIcon : palette.inkSoft,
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
                          color: palette.discIcon,
                          size: 20,
                        ),
                  tooltip: 'Use my location',
                  onPressed: _fetchingLocation ? null : _useMyLocation,
                ),
              ],
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: showError
                  ? const BorderSide(color: AppColors.criticalBrick)
                  : BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: showError
                  ? const BorderSide(color: AppColors.criticalBrick)
                  : BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: palette.discIcon, width: 1.5),
            ),
          ),
        ),
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                for (final s in _suggestions)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: palette.discIcon,
                    ),
                    title: Text(
                      s.primary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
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
            style: TextStyle(fontSize: 12, color: AppColors.criticalBrick),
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
            selectedColor: palette.primary,
            backgroundColor: palette.surface,
            side: BorderSide.none,
            shape: const StadiumBorder(),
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
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_rounded, color: palette.discIcon, size: 22),
            const SizedBox(height: 4),
            Text(
              'Add photo',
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
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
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
  const _MyRequestsTab({super.key});

  @override
  State<_MyRequestsTab> createState() => _MyRequestsTabState();
}

class _MyRequestsTabState extends State<_MyRequestsTab>
    with AutomaticKeepAliveClientMixin {
  late Future<List<AssistanceRequest>> _future;
  List<AssistanceRequest> _lastRequests = const [];
  final Set<String> _cancelling = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final future = IncidentService().fetchMyAssistanceRequests();
    setState(() {
      _future = future;
    });
    try {
      await future;
    } catch (_) {
      /* FutureBuilder displays the load failure. */
    }
  }

  Future<void> _cancel(AssistanceRequest request) async {
    HapticFeedback.selectionClick();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _CancelSosDialog(reference: request.displayId ?? request.id),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cancelling.add(request.id));
    try {
      await IncidentService().updateAssistanceStatus(request.id, 'Cancelled');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your SOS request was cancelled.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'The request could not be cancelled. It may already have been dispatched. Refresh to check its status.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _cancelling.remove(request.id));
        await _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = HomePalette.of(context);

    return RefreshIndicator(
      onRefresh: _load,
      child: FutureBuilder<List<AssistanceRequest>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              _lastRequests.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snap.hasData) _lastRequests = snap.data!;
          final requests = snap.data ?? _lastRequests;
          if (snap.hasError && requests.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'Your SOS requests are unavailable. This does not mean that no requests exist.',
                ),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            );
          }

          if (requests.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(32),
              children: [
                const SizedBox(height: 40),
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: palette.disc,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.assignment_turned_in_outlined,
                      size: 32,
                      color: palette.discIcon,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'No requests yet',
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

          return Column(
            children: [
              if (snap.hasError)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Showing previously loaded requests. Status updates are unavailable.',
                        ),
                      ),
                      TextButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                ),
              Expanded(
                child: MyRequestsList(
                  requests: requests,
                  onCancel: _cancel,
                  cancelling: _cancelling,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The "My requests" list: live requests first as full cards, finished ones
/// (resolved / cancelled) grouped below as slim rows.
class MyRequestsList extends StatelessWidget {
  const MyRequestsList({
    super.key,
    required this.requests,
    required this.onCancel,
    this.cancelling = const {},
  });

  final List<AssistanceRequest> requests;
  final void Function(AssistanceRequest) onCancel;
  final Set<String> cancelling;

  static bool _finished(AssistanceRequest r) =>
      r.status == 'Resolved' || r.status == 'Cancelled';

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final active = requests.where((r) => !_finished(r)).toList();
    final past = requests.where(_finished).toList();
    // A citizen may cancel only before help is dispatched.
    VoidCallback? cancelFor(AssistanceRequest r) =>
        const {'Pending', 'Acknowledged'}.contains(r.status)
        ? () => onCancel(r)
        : null;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        if (active.isNotEmpty) ...[
          _SectionHeader(
            label: 'Active',
            count: active.length,
            palette: palette,
          ),
          for (final r in active) ...[
            _RequestCard(
              request: r,
              palette: palette,
              onCancel: cancelFor(r),
              cancelling: cancelling.contains(r.id),
            ),
            const SizedBox(height: 10),
          ],
        ],
        if (past.isNotEmpty) ...[
          if (active.isNotEmpty) const SizedBox(height: 8),
          _SectionHeader(label: 'Past', count: past.length, palette: palette),
          Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < past.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, indent: 60, color: palette.border),
                  _PastRequestRow(request: past[i], palette: palette),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

const _kRequestSteps = ['Pending', 'Acknowledged', 'Dispatched', 'Resolved'];

const _kStepLabels = ['Sent', 'Seen', 'On the way', 'Resolved'];

/// Status look within the app palette: light-blue while waiting, solid navy
/// once help is moving, green when resolved, grey when cancelled.
({Color bg, Color ink, IconData icon, String hint}) _statusStyle(
  BuildContext context,
  String status,
) {
  final palette = HomePalette.of(context);
  return switch (status) {
    'Acknowledged' => (
      bg: palette.disc,
      ink: palette.discIcon,
      icon: Icons.visibility_rounded,
      hint: 'The response team has seen your request.',
    ),
    'Dispatched' => (
      bg: palette.primary,
      ink: Colors.white,
      icon: Icons.local_shipping_rounded,
      hint: 'Help is on the way. Stay where you are if it is safe.',
    ),
    'Resolved' => (
      bg: AppTint.of(context, AppTone.aid).bg,
      ink: AppTint.of(context, AppTone.aid).ink,
      icon: Icons.check_circle_rounded,
      hint: 'This request has been closed by the response team.',
    ),
    'Cancelled' => (
      bg: palette.surfaceAlt,
      ink: palette.inkSoft,
      icon: Icons.cancel_rounded,
      hint: 'This request was cancelled.',
    ),
    _ => (
      bg: palette.disc,
      ink: palette.discIcon,
      icon: Icons.schedule_rounded,
      hint: 'Waiting for the response team to pick it up.',
    ),
  };
}

const _kTypeIcon = <String, IconData>{
  'Rescue': Icons.sos_rounded,
  'Medical Assistance': Icons.medical_services_rounded,
  'Other': Icons.help_outline_rounded,
};

String _formatRequestDate(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  final t = dt.myr;
  return '${t.day}/${t.month}/${t.year}';
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.status,
    this.onImage = false,
    this.compact = false,
  });

  final String status;

  final bool compact;

  /// On the navy header: a white pill so it stays readable.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final s = _statusStyle(context, status);
    final palette = HomePalette.of(context);
    final bg = onImage ? palette.surface : s.bg;
    final ink = onImage && s.ink == Colors.white ? palette.primary : s.ink;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(s.icon, size: compact ? 12 : 13, color: ink),
          SizedBox(width: compact ? 4 : 5),
          Text(
            status,
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.palette,
    this.onCancel,
    this.cancelling = false,
  });

  final AssistanceRequest request;
  final HomePalette palette;

  /// Shown as the card's footer action while the request can still be cancelled.
  final VoidCallback? onCancel;
  final bool cancelling;

  @override
  Widget build(BuildContext context) {
    final typeIcon = _kTypeIcon[request.requestType] ?? Icons.sos_rounded;
    final displayId = request.displayId ?? request.id;
    final dateStr = request.createdAt != null
        ? _formatRequestDate(request.createdAt!)
        : '';
    final active =
        request.status != 'Resolved' && request.status != 'Cancelled';

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          _showDetail(context);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: active
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: palette.hero,
                            )
                          : null,
                      color: active ? null : palette.disc,
                    ),
                    child: Icon(
                      typeIcon,
                      color: active ? Colors.white : palette.discIcon,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                request.requestType,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: palette.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _StatusPill(status: request.status, compact: true),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            displayId,
                            if (dateStr.isNotEmpty) dateStr,
                            '${request.peopleAffected} ${request.peopleAffected == 1 ? 'person' : 'people'}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                request.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: palette.ink,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.place_rounded, size: 14, color: palette.discIcon),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      request.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: palette.inkSoft),
                    ),
                  ),
                  if (onCancel != null) ...[
                    const SizedBox(width: 8),
                    _CancelChip(
                      onTap: cancelling ? null : onCancel,
                      cancelling: cancelling,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) =>
      showRequestDetail(context, request, palette, onCancel: onCancel);
}

/// Opens the full request in a sheet that fits its content and scrolls
/// normally (no drag-to-resize step before the content moves).
void showRequestDetail(
  BuildContext context,
  AssistanceRequest request,
  HomePalette palette, {
  VoidCallback? onCancel,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: palette.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => _RequestDetailSheet(
      request: request,
      palette: palette,
      onCancel: onCancel == null
          ? null
          : () {
              Navigator.pop(ctx);
              onCancel();
            },
    ),
  );
}

/// Small red "Cancel" pill that sits in the card's meta row.
class _CancelChip extends StatelessWidget {
  const _CancelChip({required this.onTap, required this.cancelling});

  final VoidCallback? onTap;
  final bool cancelling;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.criticalBrick.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cancelling)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: AppColors.criticalBrick,
                ),
              const SizedBox(width: 4),
              Text(
                cancelling ? 'Cancelling…' : 'Cancel SOS',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.criticalBrick,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    required this.count,
    required this.palette,
  });

  final String label;
  final int count;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Text(
        '$label · $count',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: palette.inkSoft,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// A finished (resolved / cancelled) request as one slim row.
class _PastRequestRow extends StatelessWidget {
  const _PastRequestRow({required this.request, required this.palette});

  final AssistanceRequest request;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    final typeIcon = _kTypeIcon[request.requestType] ?? Icons.sos_rounded;
    final when = request.createdAt != null
        ? _formatRequestDate(request.createdAt!)
        : null;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        showRequestDetail(context, request, palette);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                shape: BoxShape.circle,
              ),
              child: Icon(typeIcon, size: 17, color: palette.inkSoft),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.requestType,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
                    ),
                  ),
                  Text(
                    [request.displayId ?? request.id, ?when].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: palette.inkSoft),
                  ),
                ],
              ),
            ),
            _StatusPill(status: request.status, compact: true),
            Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
          ],
        ),
      ),
    );
  }
}

class _RequestDetailSheet extends StatelessWidget {
  const _RequestDetailSheet({
    required this.request,
    required this.palette,
    this.onCancel,
  });

  final AssistanceRequest request;
  final HomePalette palette;

  /// Shown at the bottom while the request can still be cancelled.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final style = _statusStyle(context, request.status);
    final typeIcon = _kTypeIcon[request.requestType] ?? Icons.sos_rounded;
    final thumbPx = (110 * MediaQuery.devicePixelRatioOf(context)).round();

    // Sized to its content (up to 85% of the screen) and scrolled as one
    // list: no drag-to-grow step before the content moves.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: palette.hero,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              color: AppColors.urgencyRed,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              typeIcon,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  request.requestType,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  request.displayId ?? request.id,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.75),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _StatusPill(status: request.status, onImage: true),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        style.hint,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _StatusTracker(
                        currentStatus: request.status,
                        palette: palette,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Container(
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      _row(
                        Icons.place_rounded,
                        'Location',
                        request.location,
                        palette,
                      ),
                      _divider(),
                      _row(
                        Icons.people_rounded,
                        'People needing help',
                        '${request.peopleAffected}',
                        palette,
                      ),
                      if (request.disasterType != null) ...[
                        _divider(),
                        _row(
                          Icons.warning_amber_rounded,
                          'Related hazard',
                          request.disasterType!,
                          palette,
                        ),
                      ],
                      if (request.createdAt != null) ...[
                        _divider(),
                        _row(
                          Icons.schedule_rounded,
                          'Sent',
                          _formatRequestDate(request.createdAt!),
                          palette,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Text(
                  'What you told us',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    request.description,
                    style: TextStyle(
                      fontSize: 14,
                      color: palette.ink,
                      height: 1.5,
                    ),
                  ),
                ),

                if (request.mediaUrls.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Photos (${request.mediaUrls.length})',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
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
                        Widget fallback(IconData icon) => Container(
                          width: 110,
                          height: 110,
                          color: palette.surface,
                          child: Icon(icon, color: palette.inkSoft),
                        );
                        // Decoded at thumbnail size so scrolling stays smooth.
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: url.startsWith('http')
                              ? Image.network(
                                  url,
                                  width: 110,
                                  height: 110,
                                  cacheWidth: thumbPx,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      fallback(Icons.broken_image_rounded),
                                )
                              : Image.file(
                                  File(url),
                                  width: 110,
                                  height: 110,
                                  cacheWidth: thumbPx,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      fallback(Icons.image_rounded),
                                ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onCancel != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: OutlinedButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text(
                    'Help no longer needed? Cancel SOS',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.criticalBrick,
                    side: BorderSide(
                      color: AppColors.criticalBrick.withValues(alpha: 0.4),
                    ),
                    minimumSize: const Size(double.infinity, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            )
          else
            const SafeArea(top: false, child: SizedBox(height: 4)),
        ],
      ),
    );
  }

  Widget _divider() =>
      Divider(height: 1, indent: 66, endIndent: 16, color: palette.border);

  Widget _row(IconData icon, String label, String value, HomePalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.disc,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: palette.discIcon),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: palette.inkSoft),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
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

/// Step tracker drawn on the navy header: done steps in green, the current
/// step in white, the rest faded.
class _StatusTracker extends StatelessWidget {
  const _StatusTracker({required this.currentStatus, required this.palette});

  final String currentStatus;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    final cancelled = currentStatus == 'Cancelled';
    final currentIndex = _kRequestSteps.indexOf(currentStatus);
    final active = currentIndex >= 0 ? currentIndex : 0;
    final faded = Colors.white.withValues(alpha: 0.25);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _kRequestSteps.length; i++) ...[
            Expanded(
              child: Column(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cancelled
                          ? faded
                          : i < active ||
                                (i == active && currentStatus == 'Resolved')
                          ? AppColors.successGreen
                          : i == active
                          ? Colors.white
                          : faded,
                    ),
                    child:
                        !cancelled &&
                            (i < active ||
                                (i == active && currentStatus == 'Resolved'))
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 16,
                          )
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: i == active && !cancelled
                                  ? palette.hero.first
                                  : Colors.white.withValues(alpha: 0.7),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _kStepLabels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: i == active && !cancelled
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: Colors.white.withValues(
                        alpha: i <= active && !cancelled ? 1 : 0.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (i < _kRequestSteps.length - 1)
              Container(
                width: 14,
                height: 2,
                margin: const EdgeInsets.only(top: 13),
                color: !cancelled && i < active
                    ? AppColors.successGreen
                    : faded,
              ),
          ],
        ],
      ),
    );
  }
}

class _Call999Card extends StatelessWidget {
  const _Call999Card({required this.palette});

  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.heavyImpact();
          launchUrl(Uri.parse('tel:999'));
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.urgencyRed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.call_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Life in danger right now?',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Call 999 first, then send this request.',
                      style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
            ],
          ),
        ),
      ),
    );
  }
}

/// Confirmation before a citizen cancels their own SOS, in the app's style:
/// rounded surface, tinted icon disc, full-width actions.
class _CancelSosDialog extends StatelessWidget {
  const _CancelSosDialog({required this.reference});

  final String reference;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    const brick = AppColors.criticalBrick;
    return Dialog(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: brick.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cancel_outlined,
                  color: brick,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Cancel this SOS?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '#$reference',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.discIcon,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Cancel only if you no longer need this assistance. If help is '
              'still needed, keep the request open.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: palette.inkSoft,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                Navigator.pop(context, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: brick,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Cancel SOS',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.ink,
                side: BorderSide(color: palette.border),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Keep request',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
