import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Record a short emergency voice message and play it back.
///
/// Redesigned with waveform visualisation, recording timer, saved file
/// metadata and polished Play/Re-record/Delete controls.
class VoiceMessagePage extends StatefulWidget {
  const VoiceMessagePage({super.key});

  @override
  State<VoiceMessagePage> createState() => _VoiceMessagePageState();
}

class _VoiceMessagePageState extends State<VoiceMessagePage>
    with TickerProviderStateMixin {
  static const _prefsKey = 'emergency_voice_path_v1';

  final _recorder = AudioRecorder();
  final _player = AudioPlayer();

  bool _isRecording = false;
  bool _isPlaying = false;
  String? _path;
  bool _loading = true;
  int _recordSeconds = 0;
  DateTime? _savedAt;

  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _load();
    _player.playerStateStream.listen((s) {
      if (!mounted) return;
      final playing = s.playing && s.processingState != ProcessingState.completed;
      if (playing != _isPlaying) setState(() => _isPlaying = playing);
      if (s.processingState == ProcessingState.completed) {
        _player.stop();
        _waveController.stop();
        _waveController.reset();
      }
    });
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    final savedMs = prefs.getInt('${_prefsKey}_ts');
    if (!mounted) return;
    setState(() {
      _path = (saved != null && File(saved).existsSync()) ? saved : null;
      _savedAt = savedMs != null ? DateTime.fromMillisecondsSinceEpoch(savedMs) : null;
      _loading = false;
    });
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      _waveController.stop();
      _waveController.reset();
      setState(() { _isRecording = false; _recordSeconds = 0; });
      if (path != null) {
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();
        await prefs.setString(_prefsKey, path);
        await prefs.setInt('${_prefsKey}_ts', now.millisecondsSinceEpoch);
        if (mounted) setState(() { _path = path; _savedAt = now; });
      }
      return;
    }

    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission is required.')),
        );
      }
      return;
    }

    final dir = await getApplicationDocumentsDirectory();
    final filePath =
        '${dir.path}/emergency_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(), path: filePath);
    HapticFeedback.mediumImpact();
    _waveController.repeat(reverse: true);
    if (mounted) setState(() { _isRecording = true; _recordSeconds = 0; });

    // Simple second counter
    _tickSeconds();
  }

  void _tickSeconds() async {
    while (_isRecording && mounted) {
      await Future.delayed(const Duration(seconds: 1));
      if (_isRecording && mounted) setState(() => _recordSeconds++);
    }
  }

  Future<void> _togglePlay() async {
    final path = _path;
    if (path == null) return;
    if (_isPlaying) {
      await _player.stop();
      _waveController.stop();
      _waveController.reset();
      return;
    }
    try {
      await _player.setFilePath(path);
      await _player.play();
      _waveController.repeat(reverse: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not play the recording.')),
        );
      }
    }
  }

  Future<void> _delete() async {
    final path = _path;
    await _player.stop();
    _waveController.stop();
    _waveController.reset();
    if (path != null && File(path).existsSync()) {
      try { File(path).deleteSync(); } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    await prefs.remove('${_prefsKey}_ts');
    if (mounted) setState(() { _path = null; _savedAt = null; });
  }

  @override
  void dispose() {
    _waveController.dispose();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  String get _timerLabel {
    final m = _recordSeconds ~/ 60;
    final s = _recordSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatDateTime(DateTime dt) {
    final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour < 12 ? 'AM' : 'PM';
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}  •  $h:$m $period';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final hasRecording = _path != null;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text('Emergency Voice Message'),
        elevation: 0,
        leading: GestureDetector(
          child: Icon(Icons.chevron_left),
          onTap: () => Navigator.pop(context),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Info Banner ──
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.accentSoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: palette.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Record a short message (e.g. your name, condition) '
                            'to play aloud in an emergency when you cannot speak.',
                            style: TextStyle(fontSize: 12.5, color: palette.ink, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // ── Waveform Visualiser ──
                  AnimatedBuilder(
                    animation: _waveController,
                    builder: (context, _) {
                      final active = _isRecording || _isPlaying;
                      final rng = math.Random(42);
                      return SizedBox(
                        height: 64,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: List.generate(28, (i) {
                            final base = 0.15 + rng.nextDouble() * 0.65;
                            final amplitude = active
                                ? (math.sin(_waveController.value * math.pi * 2 + i * 0.4).abs() * 0.6 + 0.4)
                                : base;
                            final barH = active ? 8 + amplitude * 48 : 4 + base * 28;
                            return Container(
                              width: 3.5,
                              height: barH,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: active
                                    ? (_isRecording
                                        ? const Color(0xFFE11D48)
                                        : palette.accent)
                                    : palette.border,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            );
                          }),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  // ── Record Button + Timer ──
                  Center(
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: () { HapticFeedback.mediumImpact(); _toggleRecord(); },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            width: _isRecording ? 88 : 80,
                            height: _isRecording ? 88 : 80,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: _isRecording
                                    ? [const Color(0xFFF43F5E), const Color(0xFFBE123C)]
                                    : [palette.accent, palette.accent.withValues(alpha: 0.8)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (_isRecording ? const Color(0xFFE11D48) : palette.accent)
                                      .withValues(alpha: 0.35),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(
                              _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                              color: Colors.white,
                              size: 38,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_isRecording)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFFE11D48),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _timerLabel,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFE11D48),
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ],
                          )
                        else
                          Text(
                            hasRecording ? 'Tap to re-record' : 'Tap to start recording',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: palette.inkSoft,
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ── Saved Recording Card ──
                  if (hasRecording && !_isRecording) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: palette.accentSoft,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.graphic_eq_rounded, color: palette.accent, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Emergency Voice Message',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: palette.ink,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _savedAt != null
                                          ? 'Saved ${_formatDateTime(_savedAt!)}'
                                          : 'Saved on device  •  M4A Audio',
                                      style: TextStyle(fontSize: 11.5, color: palette.inkSoft),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _togglePlay,
                                  icon: Icon(_isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 20),
                                  label: Text(_isPlaying ? 'Stop' : 'Play'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: palette.accent,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton.icon(
                                onPressed: _delete,
                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFE11D48)),
                                label: const Text('Delete', style: TextStyle(color: Color(0xFFE11D48))),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                                  side: const BorderSide(color: Color(0xFFFFCDD2)),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
