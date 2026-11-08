import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/emergency_request_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/pending_reports_cubit.dart';
import 'package:vanguard_mobile/domain/iot/sos_relay_cubit.dart';

/// Modal bottom sheet for citizens to submit an EMERGENCY ASSISTANCE request
/// (Rescue / Medical) — distinct from reporting a disaster incident. Writes to
/// the `assistance_requests` table and feeds the web Rescue Operations queue.
class EmergencyRequestSheet extends StatefulWidget {
  const EmergencyRequestSheet({super.key});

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

  static Future<void> show(BuildContext context) async {
    final authCubit = context.read<AuthCubit>();
    final pending = context.read<PendingReportsCubit>();
    final sosRelay = context.read<SosRelayCubit>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: authCubit),
          BlocProvider(
            create: (_) => EmergencyRequestCubit(
              IncidentService(),
              MediaUploadService(),
              onQueued: pending.refresh,
              onSavedOffline: sosRelay.relay,
            ),
          ),
        ],
        child: const EmergencyRequestSheet(),
      ),
    );
  }

  @override
  State<EmergencyRequestSheet> createState() => _EmergencyRequestSheetState();
}

class _EmergencyRequestSheetState extends State<EmergencyRequestSheet> {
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
  void dispose() {
    _searchDebounce?.cancel();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  /// Debounced live place search (real coordinates), like the map search bar.
  void _onLocationChanged(String value) {
    final cubit = context.read<EmergencyRequestCubit>();
    // Keep the typed name; coordinates get set when a suggestion is chosen.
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

  String _reporterContact() {
    final user = context.read<AuthCubit>().state.user;
    final phone = user?.phone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return user?.email ?? 'anonymous';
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
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(source: source);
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
    await cubit.submit(_reporterContact());
  }

  @override
  Widget build(BuildContext context) {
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
            ),
          );
          context.read<EmergencyRequestCubit>().reset();
          Navigator.of(context).pop();
        } else if (state.error != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.error!)));
        }
      },
      child: BlocBuilder<EmergencyRequestCubit, EmergencyRequestState>(
        builder: (context, state) {
          return DraggableScrollableSheet(
            initialChildSize: 0.9,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Column(
                  children: [
                    _handle(palette),
                    _header(palette),
                    Divider(height: 1, color: palette.border),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                        children: [
                          _label('What help do you need?', palette),
                          const SizedBox(height: 8),
                          _requestTypes(context, state, palette),
                          const SizedBox(height: 20),
                          _label('Related hazard (optional)', palette),
                          const SizedBox(height: 8),
                          _disasterTypes(context, state, palette),
                          const SizedBox(height: 20),
                          _label('Describe the emergency', palette),
                          const SizedBox(height: 8),
                          _description(context, state, palette),
                          const SizedBox(height: 20),
                          _label('Your location', palette),
                          const SizedBox(height: 8),
                          _location(context, state, palette),
                          const SizedBox(height: 20),
                          _label('People needing help', palette),
                          const SizedBox(height: 8),
                          _affected(context, state, palette),
                          const SizedBox(height: 20),
                          _label('Photo (optional)', palette),
                          const SizedBox(height: 8),
                          _media(context, state, palette),
                        ],
                      ),
                    ),
                    _submitBar(context, state, palette),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _handle(HomePalette palette) => Padding(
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

  Widget _header(HomePalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
      child: Row(
        children: [
          const Icon(Icons.sos_rounded, color: Color(0xFFEF4444)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Request Emergency Help',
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
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _label(String text, HomePalette palette) => Text(
    text,
    style: TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w700,
      color: palette.ink,
    ),
  );

  Widget _requestTypes(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in EmergencyRequestSheet._requestTypes)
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
            selectedColor: const Color(0xFFEF4444),
            backgroundColor: palette.surfaceAlt,
            side: BorderSide(color: palette.border),
            showCheckmark: false,
          ),
      ],
    );
  }

  Widget _disasterTypes(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in EmergencyRequestSheet._disasterTypes)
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

  Widget _description(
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
        hintText:
            'Who needs help and why? e.g. "4 people trapped on a rooftop, '
            'water rising."',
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

  Widget _location(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final hasCoords = state.lat != null && state.lng != null && state.lat != 0;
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
            label: Text(
              hasCoords
                  ? 'Location acquired — tap to update'
                  : 'Use my current location',
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              side: BorderSide(color: palette.border),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _locationController,
          maxLength: 200,
          style: TextStyle(color: palette.ink),
          onChanged: _onLocationChanged,
          decoration: InputDecoration(
            hintText: 'Or search your address / place',
            filled: true,
            fillColor: palette.surfaceAlt,
            counterText: '',
            prefixIcon: const Icon(Icons.place_rounded, size: 20),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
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
      ],
    );
  }

  Widget _affected(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < EmergencyRequestSheet._affectedRanges.length; i++)
          ChoiceChip(
            label: Text(EmergencyRequestSheet._affectedRanges[i].label),
            selected: _selectedRangeIndex == i,
            onSelected: (_) {
              setState(() => _selectedRangeIndex = i);
              cubit.setPeopleAffected(
                EmergencyRequestSheet._affectedRanges[i].count,
              );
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

  Widget _media(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final cubit = context.read<EmergencyRequestCubit>();
    return Row(
      children: [
        OutlinedButton.icon(
          onPressed: _pickMedia,
          icon: const Icon(Icons.photo_camera_rounded, size: 18),
          label: const Text('Add photo'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            side: BorderSide(color: palette.border),
          ),
        ),
        const SizedBox(width: 12),
        if (state.mediaFiles.isNotEmpty)
          Expanded(
            child: Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < state.mediaFiles.length; i++)
                  Chip(
                    label: Text('Photo ${i + 1}'),
                    onDeleted: () => cubit.removeMedia(i),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _submitBar(
    BuildContext context,
    EmergencyRequestState state,
    HomePalette palette,
  ) {
    final busy = state.isUploading || state.isSubmitting || _fetchingLocation;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: busy ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              padding: const EdgeInsets.symmetric(vertical: 16),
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
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ),
      ),
    );
  }
}
