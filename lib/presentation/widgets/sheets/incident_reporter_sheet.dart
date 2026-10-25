import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';

import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/edge_ai/edge_ai_cubit.dart';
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
  static const _labelGap = 10.0;
  static const _sectionGap = 22.0;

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
        final suggestions = await nominatim.search(
          trimmed,
          limit: 5,
          countryCodes: 'my',
        );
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
                    if (m.locality != null && m.locality!.isNotEmpty)
                      m.locality!,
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
              foregroundColor: AppColors.criticalBrick,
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
        final nominatim = await NominatimSearchService().reverse(
          pos.latitude,
          pos.longitude,
        );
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
    final palette = HomePalette.of(context);
    final aid = AppTint.of(context, AppTone.aid);
    final ref = state.duplicateReference;

    void closeAll(BuildContext ctx) {
      Navigator.of(ctx).pop();
      context.read<IncidentReporterCubit>().reset();
      Navigator.of(context).pop();
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: palette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: aid.bg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.how_to_reg_rounded, size: 28, color: aid.ink),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    'Already reported',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Someone has already reported this hazard, thanks for looking out for others.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: palette.inkSoft,
                ),
              ),
              if (ref != null && ref.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: palette.disc,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.tag_rounded,
                          size: 18,
                          color: palette.discIcon,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Existing report',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.inkSoft,
                              ),
                            ),
                            Text(
                              ref,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 15),
              FilledButton(
                onPressed: () => closeAll(ctx),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Done',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              // const SizedBox(height: 2),
              // TextButton(
              //   onPressed: () => Navigator.of(ctx).pop(),
              //   style: TextButton.styleFrom(
              //     foregroundColor: palette.discIcon,
              //     minimumSize: const Size(double.infinity, 46),
              //   ),
              //   child: const Text(
              //     'Edit my report',
              //     style: TextStyle(fontWeight: FontWeight.w700),
              //   ),
              // ),
            ],
          ),
        ),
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
          prev.isDuplicate != curr.isDuplicate ||
          prev.queued != curr.queued ||
          prev.triageError != curr.triageError,
      listener: (context, state) {
        if (state.queued) {
          // No connection: saved on the phone, sent automatically later.
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                "You're offline, so your report is saved on this phone. "
                "It will be sent automatically when you're back online.",
              ),
              duration: Duration(seconds: 5),
            ),
          );
          context.read<IncidentReporterCubit>().reset();
          Navigator.of(context).pop();
        } else if (state.triageError != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.triageError!)));
        } else if (state.submittedId != null) {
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
                    color: palette.background,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildHandle(palette),
                      _buildHeader(context, palette),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          children: [
                            // One rhythm throughout: 10 under a label, 22
                            // between sections.
                            _sectionLabel('What is happening? *', palette),
                            const SizedBox(height: _labelGap),
                            _buildDisasterTypes(context, state, palette),
                            const SizedBox(height: _sectionGap),
                            _sectionLabel('Describe it *', palette),
                            const SizedBox(height: _labelGap),
                            _buildDescription(context, state, palette),
                            const SizedBox(height: _sectionGap),
                            _sectionLabel('Where? *', palette),
                            const SizedBox(height: _labelGap),
                            _buildLocation(context, state, palette),
                            const SizedBox(height: _sectionGap),
                            _sectionLabel(
                              'People affected (estimate)',
                              palette,
                            ),
                            const SizedBox(height: _labelGap),
                            _buildAffectedRangeChips(context, state, palette),
                            const SizedBox(height: _sectionGap),
                            _sectionLabel(
                              'Photos or video (optional)',
                              palette,
                            ),
                            const SizedBox(height: _labelGap),
                            _buildMediaRow(context, state, palette),
                            _buildPhotoTriage(context, state, palette),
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
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Report a hazard',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Help people nearby stay safe.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: palette.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          // IconButton(
          //   icon: Icon(Icons.close_rounded, color: palette.inkSoft),
          //   tooltip: 'Close',
          //   onPressed: _discardAndClose,
          // ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text, HomePalette palette) {
    // Render trailing ' *' in danger red to mark required fields.
    if (text.endsWith(' *')) {
      final base = text.substring(0, text.length - 2);
      return Text.rich(
        TextSpan(
          text: base,
          style: TextStyle(
            fontSize: 14.5,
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
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: palette.ink,
      ),
    );
  }

  static IconData _typeIcon(String type) => switch (type) {
    'Flood' => Icons.water_rounded,
    'Flash Flood' => Icons.flood_rounded,
    'Landslide' => Icons.terrain_rounded,
    'Severe Storm' => Icons.thunderstorm_rounded,
    'Forest Fire' => Icons.local_fire_department_rounded,
    'Haze' => Icons.blur_on_rounded,
    'Earthquake' => Icons.public_rounded,
    'Drought' => Icons.wb_sunny_rounded,
    _ => Icons.more_horiz_rounded,
  };

  Widget _buildDisasterTypes(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final cubit = context.read<IncidentReporterCubit>();
    return GridView.count(
      padding: EdgeInsets.zero,
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.45,
      children: [
        for (final type in IncidentReporterSheet._disasterTypes)
          _TypeTile(
            label: type,
            icon: _typeIcon(type),
            selected: state.disasterType == type,
            onTap: () {
              HapticFeedback.selectionClick();
              cubit.setDisasterType(type);
            },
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
            hintText:
                'e.g. Water is knee-deep on the main road and still rising.',
            hintStyle: TextStyle(color: palette.inkSoft.withValues(alpha: 0.8)),
            filled: true,
            fillColor: palette.surface,
            // No counter row under the field (it broke the spacing rhythm);
            // the 500-char limit is still enforced.
            counterText: '',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: palette.discIcon, width: 1.5),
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
            hintText: 'Search a place, or use my location',
            hintStyle: TextStyle(color: palette.inkSoft.withValues(alpha: 0.8)),
            filled: true,
            fillColor: palette.surface,
            counterText: '',
            prefixIcon: Icon(
              Icons.place_rounded,
              size: 20,
              color: hasCoords ? palette.discIcon : palette.inkSoft,
            ),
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
                                color: palette.discIcon,
                              ),
                        tooltip: 'Use my current location',
                        onPressed: _fetchingLocation ? null : _useMyLocation,
                      ),
                    ],
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: showError
                  ? const BorderSide(color: AppColors.criticalBrick)
                  : BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: showError
                  ? const BorderSide(color: AppColors.criticalBrick)
                  : BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: palette.discIcon, width: 1.5),
            ),
          ),
        ),

        // Real geocoded location matches as the user types.
        if (_liveGeocoded.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.travel_explore_rounded,
                      size: 14,
                      color: palette.discIcon,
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
                            color: palette.discIcon,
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
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : palette.ink,
          ),
          selectedColor: palette.primary,
          backgroundColor: palette.surface,
          side: BorderSide.none,
          shape: const StadiumBorder(),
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

  static bool _isImage(XFile f) {
    final name = f.name.toLowerCase();
    return const [
      '.jpg',
      '.jpeg',
      '.png',
      '.heic',
      '.heif',
      '.webp',
    ].any(name.endsWith);
  }

  /// "Analyse photo": the on-device model suggests the hazard type and a
  /// description from the latest photo; the citizen applies or dismisses it.
  /// Shown only when the offline AI is installed (works online or offline).
  Widget _buildPhotoTriage(
    BuildContext context,
    IncidentReporterState state,
    HomePalette palette,
  ) {
    final ready = context.select((EdgeAiCubit c) => c.state.isReady);
    final photo = state.mediaFiles.where(_isImage).lastOrNull;
    if (!ready || photo == null) return const SizedBox.shrink();
    final cubit = context.read<IncidentReporterCubit>();

    Widget card(List<Widget> children) => Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );

    if (state.isAnalysing) {
      return card([
        Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.discIcon,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Looking at your photo on this phone…',
                style: TextStyle(fontSize: 13.5, color: palette.ink),
              ),
            ),
          ],
        ),
      ]);
    }

    final t = state.triage;
    if (t != null) {
      return card([
        Row(
          children: [
            Icon(Icons.auto_awesome_rounded, size: 16, color: palette.discIcon),
            const SizedBox(width: 6),
            Text(
              'AI suggestion — check before using',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.inkSoft,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          [
            t.type ?? 'Type unclear — pick it under "What is happening?"',
            if (t.severity != null) '${t.severity} severity',
          ].join(' · '),
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        if (t.description.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            t.description,
            style: TextStyle(fontSize: 13.5, height: 1.4, color: palette.ink),
          ),
        ],
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: cubit.dismissTriage,
              child: const Text('Dismiss'),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                cubit.applyTriage();
                // Keep the text field in step with the filled-in description.
                _descriptionController.text = cubit.state.description;
              },
              style: FilledButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Use this'),
            ),
          ],
        ),
      ]);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              cubit.analysePhoto(photo);
            },
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text(
              'Analyse photo with AI',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.discIcon,
              side: BorderSide(color: palette.discIcon),
              minimumSize: const Size(double.infinity, 46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Runs on your phone, even offline. Suggests the hazard type and a '
            'description you can edit.',
            style: TextStyle(fontSize: 12, height: 1.35, color: palette.inkSoft),
          ),
        ],
      ),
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
      color: palette.background,
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(
          onPressed: busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: palette.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: busy
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      state.isUploading
                          ? 'Uploading photos…'
                          : 'Sending report…',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                )
              : const Text(
                  'Send report',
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
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_rounded, color: palette.discIcon, size: 22),
            const SizedBox(height: 4),
            Text(
              'Add',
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
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: failed
                ? Border.all(color: AppColors.criticalBrick, width: 2)
                : null,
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

/// One disaster-type choice: navy with a white icon when picked, white with
/// a light-blue icon disc otherwise.
class _TypeTile extends StatelessWidget {
  const _TypeTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Material(
      color: selected ? palette.primary : palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : palette.disc,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: selected ? Colors.white : palette.discIcon,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
