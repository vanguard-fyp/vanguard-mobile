import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';

import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_reporter_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';


/// Modal bottom sheet for citizens to report a disaster incident.
class IncidentReporterSheet extends StatefulWidget {
  const IncidentReporterSheet({super.key});

  static const _disasterTypes = <String>[
    'Flood',
    'Flash Flood',
    'Landslide',
    'Severe Storm',
    'Forest Fire',
  ];

  static const _requestTypes = <String>[
    'Rescue',
    'Medical Assistance',
    'Other',
  ];

  static const _affectedRanges = <({String label, int count})>[
    (label: '1 – 5', count: 3),
    (label: '6 – 20', count: 12),
    (label: '21 – 50', count: 35),
    (label: '51 – 100', count: 75),
    (label: '100+', count: 150),
  ];

  static Future<void> show(BuildContext context) async {
    IncidentReporterCubit? existing;
    try {
      existing = context.read<IncidentReporterCubit>();
    } catch (_) {
      existing = null;
    }

    final authCubit = context.read<AuthCubit>();
    MyReportsCubit? myReportsCubit;
    try {
      myReportsCubit = context.read<MyReportsCubit>();
    } catch (_) {}
    IncidentFeedCubit? feedCubit;
    try {
      feedCubit = context.read<IncidentFeedCubit>();
    } catch (_) {}

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return MultiBlocProvider(
          providers: [
            if (existing != null)
              BlocProvider.value(value: existing)
            else
              BlocProvider(
                create: (_) => IncidentReporterCubit(
                  IncidentService(),
                  MediaUploadService(),
                ),
              ),
            BlocProvider.value(value: authCubit),
            if (myReportsCubit != null)
              BlocProvider.value(value: myReportsCubit),
            if (feedCubit != null)
              BlocProvider.value(value: feedCubit),
          ],
          child: const IncidentReporterSheet(),
        );
      },
    );
  }

  @override
  State<IncidentReporterSheet> createState() => _IncidentReporterSheetState();
}

class _IncidentReporterSheetState extends State<IncidentReporterSheet> {
  final _descriptionController = TextEditingController();
  final _locationNameController = TextEditingController();
  bool _submitAttempted = false;
  bool _fetchingLocation = false;
  int _selectedRangeIndex = 0;
  Timer? _geocodeDebounce;
  List<Map<String, dynamic>> _liveGeocoded = [];
  bool _isLiveGeocoding = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<IncidentReporterCubit>().state;
    _descriptionController.text = state.description;
    _locationNameController.text = state.locationName;
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    _descriptionController.dispose();
    _locationNameController.dispose();
    super.dispose();
  }

  void _onLocationQueryChanged(String query, IncidentReporterCubit cubit, IncidentReporterState state) {
    _geocodeDebounce?.cancel();
    setState(() {});
    cubit.setLocation(
      lat: state.lat ?? 3.0738,
      lng: state.lng ?? 101.5183,
      name: query,
    );

    final trimmed = query.trim();
    if (trimmed.length < 3) {
      setState(() {
        _liveGeocoded = [];
        _isLiveGeocoding = false;
      });
      return;
    }

    _geocodeDebounce = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted) return;
      setState(() => _isLiveGeocoding = true);
      try {
        final lookupQuery = trimmed.toLowerCase().contains('malaysia') ? trimmed : '$trimmed, Malaysia';
        final locations = await Geocoding().locationFromAddress(lookupQuery);
        if (!mounted) return;
        if (locations.isNotEmpty) {
          final results = <Map<String, dynamic>>[];
          for (final loc in locations.take(3)) {
            String label = trimmed;
            try {
              final marks = await Geocoding().placemarkFromCoordinates(loc.latitude, loc.longitude);
              if (marks.isNotEmpty) {
                final m = marks.first;
                final parts = [
                  if (m.name != null && m.name!.isNotEmpty) m.name!,
                  if (m.locality != null && m.locality!.isNotEmpty) m.locality!,
                  if (m.administrativeArea != null && m.administrativeArea!.isNotEmpty) m.administrativeArea!,
                ];
                if (parts.isNotEmpty) label = parts.toSet().join(', ');
              }
            } catch (_) {}

            results.add({
              'name': label,
              'lat': loc.latitude,
              'lng': loc.longitude,
              'isReal': true,
            });
          }
          if (mounted) {
            setState(() {
              _liveGeocoded = results;
              _isLiveGeocoding = false;
            });
          }
        } else {
          if (mounted) setState(() => _isLiveGeocoding = false);
        }
      } catch (_) {
        if (mounted) setState(() => _isLiveGeocoding = false);
      }
    });
  }

  String _reporterContact() {
    final user = context.read<AuthCubit>().state.user;
    final phone = user?.phone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return user?.email ?? 'anonymous';
  }

  Future<void> _discardAndClose() async {
    final cubit = context.read<IncidentReporterCubit>();
    final navigator = Navigator.of(context);
    final discard = await _confirmDiscard();
    if (!discard) return;
    cubit.reset();
    navigator.pop();
  }

  Future<bool> _confirmDiscard() async {
    final cubit = context.read<IncidentReporterCubit>();
    if (!cubit.state.isDirty) return true;
    final theme = Theme.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard report?'),
        content: const Text('Your report has unsaved changes. Discard and close?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _useMyLocation() async {
    setState(() => _fetchingLocation = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );
      if (!mounted) return;

      String readableName = 'Current Location';
      try {
        final List<Placemark> placemarks = await Geocoding().placemarkFromCoordinates(
          pos.latitude,
          pos.longitude,
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          final parts = <String>[
            if (p.street != null && p.street!.isNotEmpty && !p.street!.contains('+')) p.street!,
            if (p.subLocality != null && p.subLocality!.isNotEmpty) p.subLocality!,
            if (p.locality != null && p.locality!.isNotEmpty) p.locality!,
            if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty) p.administrativeArea!,
          ];
          if (parts.isNotEmpty) {
            readableName = parts.toSet().join(', ');
          }
        }
      } catch (_) {
        if ((pos.latitude - 3.07).abs() < 0.5 && (pos.longitude - 101.5).abs() < 0.5) {
          readableName = 'Shah Alam, Selangor';
        } else if ((pos.latitude - 3.14).abs() < 0.5 && (pos.longitude - 101.69).abs() < 0.5) {
          readableName = 'Kuala Lumpur';
        } else {
          readableName = 'Selangor, Malaysia';
        }
      }

      if (!mounted) return;
      _locationNameController.text = readableName;

      context.read<IncidentReporterCubit>().setLocation(
        lat: pos.latitude,
        lng: pos.longitude,
        name: readableName,
      );
    } catch (_) {

      if (mounted) {
        _locationNameController.text = 'Shah Alam, Selangor';
        context.read<IncidentReporterCubit>().setLocation(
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
    final cubit = context.read<IncidentReporterCubit>();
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
    switch (source) {
      case _MediaChoice.galleryImage:
        final file = await picker.pickImage(source: ImageSource.gallery);
        if (file != null) cubit.addMedia(file);
      case _MediaChoice.cameraImage:
        final file = await picker.pickImage(source: ImageSource.camera);
        if (file != null) cubit.addMedia(file);
      case _MediaChoice.galleryVideo:
        final file = await picker.pickVideo(source: ImageSource.gallery);
        if (file != null) {
          final bytes = await file.length();
          cubit.addMediaChecked(file, bytes);
        }
    }
  }

  Future<void> _submit() async {
    setState(() => _submitAttempted = true);
    final cubit = context.read<IncidentReporterCubit>();
    if (!cubit.state.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please describe the situation (min 10 chars) and set location.')),
      );
      return;
    }
    await cubit.submit(_reporterContact());
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return BlocListener<IncidentReporterCubit, IncidentReporterState>(
      listenWhen: (prev, curr) =>
          prev.submittedId != curr.submittedId || prev.error != curr.error,
      listener: (context, state) {
        if (state.submittedId != null) {
          final id = state.submittedDisplayId ?? state.submittedId!;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Report submitted successfully — #$id')));

          if (state.createdIncident != null) {
            try {
              context.read<MyReportsCubit>().addReport(state.createdIncident!);
            } catch (_) {}
          }
          try {
            context.read<MyReportsCubit>().loadMyReports(_reporterContact());
          } catch (_) {}
          try {
            context.read<IncidentFeedCubit>().loadFeed(null);
          } catch (_) {}

          context.read<IncidentReporterCubit>().reset();
          Navigator.of(context).pop();
        } else if (state.error != null) {

          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(state.error!)));
        }
      },
      child: BlocBuilder<IncidentReporterCubit, IncidentReporterState>(
        builder: (context, state) {
          return PopScope(
            canPop: !state.isDirty,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              _discardAndClose();
            },
            child: DraggableScrollableSheet(
              initialChildSize: 0.9,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              expand: false,
              builder: (context, scrollController) {
                return Container(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).padding.bottom,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildHandle(palette),
                      _buildHeader(context, palette),
                      Divider(height: 1, color: palette.border),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          children: [
                            _sectionLabel('Disaster type', palette),
                            const SizedBox(height: 8),
                            _buildDisasterTypes(context, state, palette),
                            const SizedBox(height: 20),
                            _sectionLabel('Assistance Needed', palette),
                            const SizedBox(height: 8),
                            _buildRequestTypes(context, state, palette),
                            const SizedBox(height: 20),
                            _sectionLabel('Describe the situation', palette),
                            const SizedBox(height: 8),
                            _buildDescription(context, state, palette),
                            const SizedBox(height: 20),
                            _sectionLabel('Incident Location', palette),
                            const SizedBox(height: 8),
                            _buildLocation(context, state, palette),
                            const SizedBox(height: 20),
                            _sectionLabel('Estimated People Affected', palette),
                            const SizedBox(height: 8),
                            _buildAffectedRangeChips(context, state, palette),
                            const SizedBox(height: 20),
                            _sectionLabel('Photos & Video (Optional)', palette),
                            const SizedBox(height: 8),
                            _buildMediaRow(context, state, palette),
                          ],
                        ),
                      ),
                      _buildSubmitBar(context, state, palette),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  // ── Sections ───────────────────────────────────────────────────────────

  Widget _buildHandle(HomePalette palette) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: palette.inkSoft.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );

  Widget _buildHeader(BuildContext context, HomePalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Report an Incident',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Close',
            onPressed: _discardAndClose,
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text, HomePalette palette) => Text(
    text,
    style: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w700,
      color: palette.ink,
    ),
  );

  Widget _buildDisasterTypes(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in IncidentReporterSheet._disasterTypes)
          ChoiceChip(
            label: Text(type),
            selected: state.disasterType == type,
            onSelected: (_) => cubit.setDisasterType(type),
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

  Widget _buildRequestTypes(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in IncidentReporterSheet._requestTypes)
          ChoiceChip(
            label: Text(type),
            selected: state.requestType == type,
            onSelected: (_) => cubit.setRequestType(type),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: state.requestType == type ? Colors.white : palette.ink,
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
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    final len = state.description.trim().length;
    final showError = _submitAttempted && len < 10;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _descriptionController,
          maxLength: 500,
          maxLines: 3,
          onChanged: cubit.setDescription,
          style: TextStyle(color: palette.ink),
          decoration: InputDecoration(
            hintText: 'What is happening? Describe road condition, water level, or urgency.',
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
            errorText: showError ? 'Please add at least 10 characters.' : null,
          ),
        ),
      ],
    );
  }

  static const _locationSuggestions = [
    {'name': 'Taman Sri Muda, Shah Alam', 'lat': 3.0334, 'lng': 101.5361},
    {'name': 'Klang City Centre, Selangor', 'lat': 3.0449, 'lng': 101.4456},
    {'name': 'Bukit Antarabangsa, Ampang', 'lat': 3.2008, 'lng': 101.7617},
    {'name': 'Petaling Jaya, Selangor', 'lat': 3.1073, 'lng': 101.6067},
    {'name': 'Subang Jaya, Selangor', 'lat': 3.0567, 'lng': 101.5851},
    {'name': 'Bangsar, Kuala Lumpur', 'lat': 3.1292, 'lng': 101.6784},
    {'name': 'Cheras, Kuala Lumpur', 'lat': 3.0984, 'lng': 101.7454},
    {'name': 'SMART Tunnel, Kuala Lumpur', 'lat': 3.1319, 'lng': 101.7058},
    {'name': 'Putrajaya Administrative Centre', 'lat': 2.9264, 'lng': 101.6964},
    {'name': 'Cyberjaya, Selangor', 'lat': 2.9213, 'lng': 101.6559},
    {'name': 'Kajang, Selangor', 'lat': 2.9935, 'lng': 101.7871},
    {'name': 'Rawang, Selangor', 'lat': 3.3217, 'lng': 101.5767},
    {'name': 'Segamat River Basin, Johor', 'lat': 2.5148, 'lng': 102.8158},
    {'name': 'Johor Bahru City, Johor', 'lat': 1.4927, 'lng': 103.7414},
    {'name': 'Batu Pahat, Johor', 'lat': 1.8548, 'lng': 102.9325},
    {'name': 'Muar, Johor', 'lat': 2.0442, 'lng': 102.5689},
    {'name': 'Temerloh River, Pahang', 'lat': 3.4485, 'lng': 102.4168},
    {'name': 'Kuantan, Pahang', 'lat': 3.8077, 'lng': 103.3260},
    {'name': 'Cameron Highlands, Pahang', 'lat': 4.4721, 'lng': 101.3804},
    {'name': 'George Town, Penang', 'lat': 5.4141, 'lng': 100.3288},
    {'name': 'Bayan Lepas, Penang', 'lat': 5.2952, 'lng': 100.2642},
    {'name': 'Butterworth, Penang', 'lat': 5.3991, 'lng': 100.3638},
    {'name': 'Ipoh, Perak', 'lat': 4.5975, 'lng': 101.0901},
    {'name': 'Taiping, Perak', 'lat': 4.8500, 'lng': 100.7400},
    {'name': 'Seremban, Negeri Sembilan', 'lat': 2.7258, 'lng': 101.9424},
    {'name': 'Melaka City, Melaka', 'lat': 2.1896, 'lng': 102.2501},
    {'name': 'Kota Bharu, Kelantan', 'lat': 6.1254, 'lng': 102.2381},
    {'name': 'Kuala Terengganu, Terengganu', 'lat': 5.3117, 'lng': 103.1324},
    {'name': 'Alor Setar, Kedah', 'lat': 6.1248, 'lng': 100.3678},
    {'name': 'Kuching Waterfront, Sarawak', 'lat': 1.5533, 'lng': 110.3592},
    {'name': 'Miri, Sarawak', 'lat': 4.3995, 'lng': 113.9914},
    {'name': 'Kota Kinabalu, Sabah', 'lat': 5.9804, 'lng': 116.0735},
    {'name': 'Sandakan, Sabah', 'lat': 5.8402, 'lng': 118.1179},
  ];

  Widget _buildLocation(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    final hasCoords = state.lat != null && state.lng != null && state.lat != 0;
    final showError = _submitAttempted && !hasCoords && _locationNameController.text.isEmpty;

    final locText = _locationNameController.text.trim().toLowerCase();
    final matchingSuggestions = _locationSuggestions.where((loc) {
      if (locText.isEmpty) return false;
      return (loc['name'] as String).toLowerCase().contains(locText);
    }).take(4).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _fetchingLocation ? null : _useMyLocation,
            icon: _fetchingLocation
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location_rounded, size: 18),
            label: Text(hasCoords ? 'Location acquired — Tap to update' : 'Use My Current Location'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              side: BorderSide(color: palette.border),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _locationNameController,
          maxLength: 200,
          style: TextStyle(color: palette.ink),
          onChanged: (v) => _onLocationQueryChanged(v, cubit, state),
          decoration: InputDecoration(
            hintText: 'Type place name or address (e.g. Klang, Shah Alam, Bangsar)',
            filled: true,
            fillColor: palette.surfaceAlt,
            counterText: '',
            prefixIcon: const Icon(Icons.place_rounded, size: 20),
            suffixIcon: _isLiveGeocoding
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: Center(
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : (_locationNameController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _geocodeDebounce?.cancel();
                          _locationNameController.clear();
                          setState(() {
                            _liveGeocoded = [];
                            _isLiveGeocoding = false;
                          });
                          cubit.setLocation(lat: 0, lng: 0, name: '');
                        },
                      )),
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

        // Dynamic Real Location Suggestions as user types
        if (_liveGeocoded.isNotEmpty || matchingSuggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.travel_explore_rounded, size: 14, color: palette.accent),
                    const SizedBox(width: 4),
                    Text(
                      _liveGeocoded.isNotEmpty ? 'Real Location Matches' : 'Suggested Locations',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: palette.inkSoft),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final sug in [
                  ..._liveGeocoded,
                  ...matchingSuggestions.where((s) => !_liveGeocoded.any((l) => (l['name'] as String).toLowerCase() == (s['name'] as String).toLowerCase())),
                ].take(4))
                  InkWell(
                    onTap: () {
                      final name = sug['name'] as String;
                      final lat = sug['lat'] as double;
                      final lng = sug['lng'] as double;
                      _geocodeDebounce?.cancel();
                      _locationNameController.text = name;
                      setState(() {
                        _liveGeocoded = [];
                        _isLiveGeocoding = false;
                      });
                      cubit.setLocation(lat: lat, lng: lng, name: name);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Row(
                        children: [
                          Icon(Icons.location_on_outlined, size: 16, color: palette.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sug['name'] as String,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.ink),
                            ),
                          ),
                          Icon(Icons.north_west_rounded, size: 14, color: palette.inkSoft),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ] else if (_locationNameController.text.isEmpty) ...[
          // Quick hotspot chips when field is empty
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildQuickLocationChip('Taman Sri Muda', 3.0334, 101.5361, cubit, palette),
                const SizedBox(width: 6),
                _buildQuickLocationChip('Klang City', 3.0449, 101.4456, cubit, palette),
                const SizedBox(width: 6),
                _buildQuickLocationChip('Bukit Antarabangsa', 3.2008, 101.7617, cubit, palette),
                const SizedBox(width: 6),
                _buildQuickLocationChip('KL City', 3.1390, 101.6869, cubit, palette),
                const SizedBox(width: 6),
                _buildQuickLocationChip('George Town', 5.4141, 100.3288, cubit, palette),
              ],
            ),
          ),
        ],

        if (showError) ...[
          const SizedBox(height: 6),
          const Text(
            'A location is required to submit a report.',
            style: TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
          ),
        ],
      ],
    );
  }

  Widget _buildQuickLocationChip(
    String name,
    double lat,
    double lng,
    IncidentReporterCubit cubit,
    HomePalette palette,
  ) {
    return ActionChip(
      avatar: const Icon(Icons.place_outlined, size: 14),
      label: Text(name, style: TextStyle(fontSize: 11.5, color: palette.ink)),
      backgroundColor: palette.surfaceAlt,
      side: BorderSide(color: palette.border),
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onPressed: () {
        _locationNameController.text = name;
        setState(() {});
        cubit.setLocation(lat: lat, lng: lng, name: name);
      },
    );
  }

  Widget _buildAffectedRangeChips(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(IncidentReporterSheet._affectedRanges.length, (i) {
        final r = IncidentReporterSheet._affectedRanges[i];
        final selected = _selectedRangeIndex == i;
        return ChoiceChip(
          label: Text('${r.label} people'),
          selected: selected,
          onSelected: (_) {
            setState(() => _selectedRangeIndex = i);
            cubit.setAffectedCount(r.count);
          },
          labelStyle: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : palette.ink,
          ),
          selectedColor: palette.accent,
          backgroundColor: palette.surfaceAlt,
          side: BorderSide(color: palette.border),
          showCheckmark: false,
        );
      }),
    );
  }

  Widget _buildMediaRow(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    final canAddMore = state.mediaFiles.length < 5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 84,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (canAddMore) _AddMediaTile(onTap: _pickMedia, palette: palette),
              for (var i = 0; i < state.mediaFiles.length; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: _MediaThumb(
                    file: state.mediaFiles[i],
                    failed: state.failedUploads.contains(i),
                    onRemove: () => cubit.removeMedia(i),
                    palette: palette,
                  ),
                ),
            ],
          ),
        ),
        if (state.rejectedMedia.isNotEmpty) ...[
          const SizedBox(height: 8),
          const _InlineError(
            message: 'A video exceeded 50 MB and was skipped.',
            color: Color(0xFFDC2626),
          ),
        ],
        if (state.failedUploads.isNotEmpty) ...[
          const SizedBox(height: 8),
          const _InlineError(
            message: 'Some attachments failed to upload. Remove or retry.',
            color: Color(0xFFDC2626),
          ),
        ],
      ],
    );
  }

  Widget _buildSubmitBar(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final busy = state.isUploading || state.isSubmitting;
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        12 + MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 50,
        child: FilledButton(
          onPressed: busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: palette.accent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: busy
              ? const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Submitting Report…',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                )
              : const Text(
                  'Submit Citizen Report',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ),
    );
  }
}

enum _MediaChoice { galleryImage, cameraImage, galleryVideo }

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
            Icon(Icons.add_a_photo_rounded, color: palette.accent, size: 22),
            const SizedBox(height: 4),
            Text(
              'Add Media',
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
    required this.failed,
    required this.onRemove,
    required this.palette,
  });

  final XFile file;
  final bool failed;
  final VoidCallback onRemove;
  final HomePalette palette;

  bool get _isVideo {
    final name = file.name.toLowerCase();
    return name.endsWith('.mp4') ||
        name.endsWith('.mov') ||
        name.endsWith('.avi') ||
        name.endsWith('.mkv') ||
        (file.mimeType?.startsWith('video/') ?? false);
  }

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
            border: failed ? Border.all(color: const Color(0xFFDC2626), width: 2) : Border.all(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: _isVideo
              ? Center(
                  child: Icon(
                    Icons.play_circle_fill_rounded,
                    color: palette.inkSoft,
                    size: 32,
                  ),
                )
              : Image.file(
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

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.error_outline_rounded, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            style: TextStyle(fontSize: 12, color: color),
          ),
        ),
      ],
    );
  }
}
