import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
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
      final playing =
          s.playing && s.processingState != ProcessingState.completed;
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
      _savedAt = savedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(savedMs)
          : null;
      _loading = false;
    });
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      _waveController.stop();
      _waveController.reset();
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
      });
      if (path != null) {
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now();
        await prefs.setString(_prefsKey, path);
        await prefs.setInt('${_prefsKey}_ts', now.millisecondsSinceEpoch);
        if (mounted) {
          setState(() {
            _path = path;
            _savedAt = now;
          });
        }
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
    if (mounted) {
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
      });
    }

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
      try {
        File(path).deleteSync();
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    await prefs.remove('${_prefsKey}_ts');
    if (mounted) {
      setState(() {
        _path = null;
        _savedAt = null;
      });
    }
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
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour < 12 ? 'AM' : 'PM';
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}  •  $h:$m $period';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final hasRecording = _path != null;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.chevron_left, color: palette.ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Voice message',
          style: TextStyle(
            color: palette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                // ── Recorder: navy card with waveform, button and timer ──
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: palette.hero,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _isRecording
                            ? 'Recording…'
                            : hasRecording
                            ? 'Your message is ready'
                            : 'Record your message',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Say your name, condition and anything responders '
                        'need. It plays aloud when you cannot speak.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 18),
                      _Waveform(
                        controller: _waveController,
                        active: _isRecording || _isPlaying,
                        recording: _isRecording,
                      ),
                      const SizedBox(height: 18),
                      Semantics(
                        button: true,
                        label: _isRecording ? 'Stop recording' : 'Record',
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.mediumImpact();
                            _toggleRecord();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: _isRecording ? 84 : 76,
                            height: _isRecording ? 84 : 76,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              // Red only while actually recording.
                              color: _isRecording
                                  ? AppColors.urgencyRed
                                  : Colors.white,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                                width: 6,
                                strokeAlign: BorderSide.strokeAlignOutside,
                              ),
                            ),
                            child: Icon(
                              _isRecording
                                  ? Icons.stop_rounded
                                  : Icons.mic_rounded,
                              color: _isRecording
                                  ? Colors.white
                                  : palette.hero.first,
                              size: 36,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _isRecording
                            ? _timerLabel
                            : hasRecording
                            ? 'Tap to record again'
                            : 'Tap to start',
                        style: TextStyle(
                          color: Colors.white.withValues(
                            alpha: _isRecording ? 1 : 0.85,
                          ),
                          fontSize: _isRecording ? 18 : 13.5,
                          fontWeight: _isRecording
                              ? FontWeight.w800
                              : FontWeight.w600,
                          letterSpacing: _isRecording ? 1.2 : 0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Saved recording ──
                if (hasRecording && !_isRecording)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: palette.disc,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.graphic_eq_rounded,
                                color: palette.discIcon,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Emergency voice message',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: palette.ink,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _savedAt != null
                                        ? 'Saved ${_formatDateTime(_savedAt!)}'
                                        : 'Saved on this phone',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: palette.inkSoft,
                                    ),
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
                                icon: Icon(
                                  _isPlaying
                                      ? Icons.stop_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 22,
                                ),
                                label: Text(
                                  _isPlaying ? 'Stop' : 'Play aloud',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: palette.primary,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              onPressed: _delete,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                              ),
                              label: const Text(
                                'Delete',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.criticalBrick,
                                side: BorderSide(
                                  color: AppColors.criticalBrick.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                else if (!_isRecording)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: palette.disc,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.lightbulb_outline_rounded,
                            color: palette.discIcon,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Example: "My name is Aina. I have asthma and '
                            'my inhaler is in my bag. Please call my husband."',
                            style: TextStyle(
                              fontSize: 13,
                              color: palette.inkSoft,
                              height: 1.4,
                            ),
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

/// Bars that sit still when idle and ripple while recording or playing.
class _Waveform extends StatelessWidget {
  const _Waveform({
    required this.controller,
    required this.active,
    required this.recording,
  });

  final Animation<double> controller;
  final bool active;
  final bool recording;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final rng = math.Random(42);
        return SizedBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(28, (i) {
              final base = 0.15 + rng.nextDouble() * 0.65;
              final amplitude = active
                  ? math
                            .sin(controller.value * math.pi * 2 + i * 0.4)
                            .abs() *
                        0.6 +
                    0.4
                  : base;
              final barH = active ? 8 + amplitude * 42 : 4 + base * 24;
              return Container(
                width: 3.5,
                height: barH,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: active
                      ? (recording
                            ? AppColors.urgencyRedLight
                            : Colors.white)
                      : Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
