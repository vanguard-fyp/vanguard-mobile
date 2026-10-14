import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';

import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_reporter_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/domain/weather/weather_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Modal bottom sheet for citizens to report a disaster incident.
class IncidentReporterSheet extends StatefulWidget {
  const IncidentReporterSheet({super.key});

  // ── DB-schema-aligned disaster types (CHECK constraint in incidents table).
  // Matches exactly: 'Flood' | 'Flash Flood' | 'Landslide' | 'Severe Storm' | 'Forest Fire'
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
    WeatherCubit? weatherCubit;
    try {
      weatherCubit = context.read<WeatherCubit>();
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
            if (feedCubit != null) BlocProvider.value(value: feedCubit),
            if (weatherCubit != null) BlocProvider.value(value: weatherCubit),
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

  // Extracted from reverse geocoding — passed in the submit payload.
  String? _district;
  String? _postcode;
  String? _state;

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

  void _onLocationQueryChanged(
    String query,
    IncidentReporterCubit cubit,
    IncidentReporterState state,
  ) {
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

    _geocodeDebounce = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      setState(() => _isLiveGeocoding = true);
      try {
        final nominatim = NominatimSearchService();
        final suggestions = await nominatim.search(trimmed, limit: 5, countryCodes: 'my');
        if (!mounted) return;
        if (suggestions.isNotEmpty) {
          final results = <Map<String, dynamic>>[];
          for (final s in suggestions) {
            results.add({
              'name': s.displayName,
              'lat': s.location.latitude,
              'lng': s.location.longitude,
              'district': s.district,
              'postcode': s.postcode,
              'state': s.state,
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
          // Fallback to geocoding if OpenStreetMap returns empty
          final lookupQuery = trimmed.toLowerCase().contains('malaysia')
              ? trimmed
              : '$trimmed, Malaysia';
          final locations = await Geocoding().locationFromAddress(lookupQuery);
          if (!mounted) return;
          if (locations.isNotEmpty) {
            final results = <Map<String, dynamic>>[];
            for (final loc in locations.take(3)) {
              String label = trimmed;
              String? district;
              String? postcode;
              String? state;
              try {
                final marks = await Geocoding().placemarkFromCoordinates(
                  loc.latitude,
                  loc.longitude,
                );
                if (marks.isNotEmpty) {
                  final m = marks.first;
                  district = m.subAdministrativeArea?.isNotEmpty == true
                      ? m.subAdministrativeArea
                      : m.subLocality;
                  postcode = m.postalCode?.isNotEmpty == true
                      ? m.postalCode
                      : RegExp(r'\b\d{5}\b').firstMatch(trimmed)?.group(0);
                  state = m.administrativeArea?.isNotEmpty == true
                      ? m.administrativeArea
                      : null;
                  final parts = [
                    if (m.name != null && m.name!.isNotEmpty) m.name!,
                    if (m.locality != null && m.locality!.isNotEmpty) m.locality!,
                    ?state,
                  ];
                  if (parts.isNotEmpty) label = parts.toSet().join(', ');
                }
              } catch (_) {
                postcode = RegExp(r'\b\d{5}\b').firstMatch(trimmed)?.group(0);
              }

              results.add({
                'name': label,
                'lat': loc.latitude,
                'lng': loc.longitude,
                'district': district,
                'postcode': postcode,
                'state': state,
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

  /// Returns the current weather condition string from the WeatherCubit, or
  /// 'Clear' as the DB-default fallback when no weather data is available.
  String _currentWeatherCondition() {
    try {
      final weatherState = context.read<WeatherCubit>().state;
      final data = weatherState.data;
      if (data != null && data.isNotEmpty) {
        return data.first.condition.isNotEmpty ? data.first.condition : 'Clear';
      }
    } catch (_) {}
    return 'Clear';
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
        content: const Text(
          'Your report has unsaved changes. Discard and close?',
        ),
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
      String? district;
      String? postcode;
      String? state;

      try {
        final nominatim = await NominatimSearchService().reverse(pos.latitude, pos.longitude);
        if (nominatim != null) {
          readableName = nominatim.primary;
          if (nominatim.secondary.isNotEmpty) {
            readableName = '${nominatim.primary}, ${nominatim.secondary}';
          }
          district = nominatim.district;
          postcode = nominatim.postcode;
          state = nominatim.state;
        } else {
          final List<Placemark> placemarks = await Geocoding()
              .placemarkFromCoordinates(pos.latitude, pos.longitude);
          if (placemarks.isNotEmpty) {
            final p = placemarks.first;
            district = p.subAdministrativeArea?.isNotEmpty == true
                ? p.subAdministrativeArea
                : p.subLocality;
            postcode = p.postalCode?.isNotEmpty == true ? p.postalCode : null;
            state = p.administrativeArea?.isNotEmpty == true
                ? p.administrativeArea
                : null;

            final parts = <String>[
              if (p.street != null &&
                  p.street!.isNotEmpty &&
                  !p.street!.contains('+'))
                p.street!,
              if (p.subLocality != null && p.subLocality!.isNotEmpty)
                p.subLocality!,
              if (p.locality != null && p.locality!.isNotEmpty) p.locality!,
              ?state,
            ];
            if (parts.isNotEmpty) {
              readableName = parts.toSet().join(', ');
            }
          }
        }
      } catch (_) {
        if ((pos.latitude - 3.07).abs() < 0.5 &&
            (pos.longitude - 101.5).abs() < 0.5) {
          readableName = 'Shah Alam, Selangor';
          district = 'Petaling';
          state = 'Selangor';
          postcode = '40000';
        } else if ((pos.latitude - 3.14).abs() < 0.5 &&
            (pos.longitude - 101.69).abs() < 0.5) {
          readableName = 'Kuala Lumpur';
          district = 'Kuala Lumpur';
          state = 'Kuala Lumpur';
          postcode = '50480';
        } else {
          readableName = 'Selangor, Malaysia';
          state = 'Selangor';
          district = 'Petaling';
          postcode = '40000';
        }
      }

      if (!mounted) return;
      _locationNameController.text = readableName;
      setState(() {
        _district = district;
        _postcode = postcode;
        _state = state;
      });

      context.read<IncidentReporterCubit>().setLocation(
        lat: pos.latitude,
        lng: pos.longitude,
        name: readableName,
      );
    } catch (_) {
      if (mounted) {
        _locationNameController.text = 'Shah Alam, Selangor';
        setState(() {
          _district = 'Petaling';
          _state = 'Selangor';
          _postcode = null;
        });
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
        const SnackBar(
          content: Text(
            'Please describe the situation (min 10 chars) and set location.',
          ),
        ),
      );
      return;
    }
    await cubit.submit(
      _reporterContact(),
      district: _district,
      postcode: _postcode,
      stateProvince: _state,
      weatherCondition: _currentWeatherCondition(),
    );
  }

  /// Informs the citizen that this disaster was already reported. The sheet is
  /// left open so they can review or dismiss it.
  void _showDuplicateDialog(BuildContext context, IncidentReporterState state) {
    final theme = Theme.of(context);
    final ref = state.duplicateReference;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          Icons.info_outline_rounded,
          color: theme.colorScheme.primary,
        ),
        title: const Text('Already reported'),
        content: Text(
          ref != null && ref.isNotEmpty
              ? 'This disaster has already been reported (Report #$ref). '
                    'Responders are already aware — no need to submit it again.'
              : (state.error ?? 'This disaster has already been reported.'),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              context.read<IncidentReporterCubit>().reset();
              Navigator.of(context).pop();
            },
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return BlocListener<IncidentReporterCubit, IncidentReporterState>(
      listenWhen: (prev, curr) =>
          prev.submittedId != curr.submittedId ||
          prev.error != curr.error ||
          prev.isDuplicate != curr.isDuplicate,
      listener: (context, state) {
        if (state.submittedId != null) {
          final id = state.submittedDisplayId ?? state.submittedId!;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Report submitted successfully — #$id')),
          );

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
        } else if (state.isDuplicate) {
          // Duplicate disaster report — inform the citizen and keep the sheet
          // open so they can adjust or close it themselves.
          _showDuplicateDialog(context, state);
        } else if (state.error != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.error!)));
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
                            _sectionLabel('Disaster type *', palette),
                            const SizedBox(height: 8),
                            _buildDisasterTypes(context, state, palette),
                            const SizedBox(height: 20),
                            _sectionLabel('Describe the situation *', palette),
                            const SizedBox(height: 8),
                            _buildDescription(context, state, palette),
                            const SizedBox(height: 20),
                            _sectionLabel('Incident Location *', palette),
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

  Widget _sectionLabel(String text, HomePalette palette) {
    // Render trailing ' *' in danger red to mark required fields.
    if (text.endsWith(' *')) {
      final base = text.substring(0, text.length - 2);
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
                color: AppColors.criticalBrick,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }
    return Text(
      text,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: palette.ink,
      ),
    );
  }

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

  Widget _buildLocation(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    final hasCoords = state.lat != null && state.lng != null && state.lat != 0;
    final showError =
        _submitAttempted && !hasCoords && _locationNameController.text.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _locationNameController,
          maxLength: 200,
          style: TextStyle(color: palette.ink),
          onChanged: (v) => _onLocationQueryChanged(v, cubit, state),
          decoration: InputDecoration(
            hintText: 'Search address / place (e.g. Klang, Shah Alam)',
            filled: true,
            fillColor: palette.surfaceAlt,
            counterText: '',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            // "Use my current location" is now a compact icon beside the field.
            suffixIcon: _isLiveGeocoding
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_locationNameController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          tooltip: 'Clear',
                          onPressed: () {
                            _geocodeDebounce?.cancel();
                            _locationNameController.clear();
                            setState(() {
                              _liveGeocoded = [];
                              _isLiveGeocoding = false;
                            });
                            cubit.setLocation(lat: 0, lng: 0, name: '');
                          },
                        ),
                      IconButton(
                        icon: _fetchingLocation
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                Icons.my_location_rounded,
                                size: 20,
                                color: hasCoords
                                    ? palette.accent
                                    : palette.inkSoft,
                              ),
                        tooltip: 'Use my current location',
                        onPressed: _fetchingLocation ? null : _useMyLocation,
                      ),
                    ],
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

        // Real geocoded location matches as the user types.
        if (_liveGeocoded.isNotEmpty) ...[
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
                    Icon(
                      Icons.travel_explore_rounded,
                      size: 14,
                      color: palette.accent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Location matches',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.inkSoft,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final sug in _liveGeocoded.take(5))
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
                        // Persist district/postcode/state from the geocoded result.
                        _district = sug['district'] as String?;
                        _postcode = sug['postcode'] as String?;
                        _state = sug['state'] as String?;
                      });
                      cubit.setLocation(lat: lat, lng: lng, name: name);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 16,
                            color: palette.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sug['name'] as String,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: palette.ink,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.north_west_rounded,
                            size: 14,
                            color: palette.inkSoft,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],

        if (showError) ...[
          const SizedBox(height: 6),
          const Text(
            'A location is required to submit a report.',
            style: TextStyle(fontSize: 12, color: AppColors.criticalBrick),
          ),
        ],
      ],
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
      children: List.generate(IncidentReporterSheet._affectedRanges.length, (
        i,
      ) {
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
              if (canAddMore)
                _AddMediaTile(onTap: _pickMedia, palette: palette),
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
            color: AppColors.criticalBrick,
          ),
        ],
        if (state.failedUploads.isNotEmpty) ...[
          const SizedBox(height: 8),
          const _InlineError(
            message: 'Some attachments failed to upload. Remove or retry.',
            color: AppColors.criticalBrick,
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
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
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
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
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
            border: failed
                ? Border.all(color: AppColors.criticalBrick, width: 2)
                : Border.all(color: palette.border),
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
          child: Text(message, style: TextStyle(fontSize: 12, color: color)),
        ),
      ],
    );
  }
}
