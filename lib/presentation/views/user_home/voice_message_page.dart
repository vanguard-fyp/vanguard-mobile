import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

/// Record and replay an emergency voice message locally, or type one that is
/// read aloud by the phone's voice (for people who cannot speak). Either can
/// repeat until stopped.
class VoiceMessagePage extends StatefulWidget {
  const VoiceMessagePage({super.key});

  @override
  State<VoiceMessagePage> createState() => _VoiceMessagePageState();
}

class _VoiceMessagePageState extends State<VoiceMessagePage>
    with TickerProviderStateMixin {
  static const _prefsKey = 'emergency_voice_path_v1';
  static const _textKey = 'emergency_voice_text_v1';
  static const _repeatKey = 'emergency_voice_repeat_v1';
  static const _repeatGap = Duration(milliseconds: 900);

  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _tts = FlutterTts();
  final _textCtrl = TextEditingController();

  bool _repeat = false;
  bool _typeMode = false;
  bool _isSpeaking = false;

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
    _tts.awaitSpeakCompletion(true);
    _tts.setSpeechRate(0.45);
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
      _textCtrl.text = prefs.getString(_textKey) ?? '';
      _repeat = prefs.getBool(_repeatKey) ?? false;
      // Open on the message the person already has.
      _typeMode = _path == null && _textCtrl.text.trim().isNotEmpty;
      _loading = false;
    });
  }

  Future<void> _setRepeat(bool on) async {
    setState(() => _repeat = on);
    // Applies at once to a recording that is already playing.
    await _player.setLoopMode(on ? LoopMode.one : LoopMode.off);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_repeatKey, on);
  }

  Future<void> _saveText(String text) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_textKey, text);
  }

  Future<void> _setMode(bool type) async {
    if (_isRecording || type == _typeMode) return;
    await _stopSpeaking();
    await _player.stop();
    if (mounted) setState(() => _typeMode = type);
  }

  void _stopWave() {
    _waveController.stop();
    _waveController.reset();
  }

  Future<void> _stopSpeaking() async {
    if (!_isSpeaking) return;
    setState(() => _isSpeaking = false);
    await _tts.stop();
    _stopWave();
  }

  /// Reads the typed message aloud, again and again while Repeat is on.
  Future<void> _toggleSpeak() async {
    if (_isSpeaking) return _stopSpeaking();
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    if (_isPlaying) await _player.stop();
    setState(() => _isSpeaking = true);
    _waveController.repeat(reverse: true);
    try {
      do {
        await _tts.speak(text);
        if (!_repeat || !_isSpeaking || !mounted) break;
        await Future.delayed(_repeatGap);
      } while (_repeat && _isSpeaking && mounted);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This phone could not read the text aloud.'),
          ),
        );
      }
    }
    if (mounted && _isSpeaking) {
      setState(() => _isSpeaking = false);
      _stopWave();
    }
  }

  Future<void> _toggleRecord() async {
    if (!_isRecording) {
      await _stopSpeaking();
      await _player.stop();
    }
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
    await _stopSpeaking();
    try {
      await _player.setFilePath(path);
      await _player.setLoopMode(_repeat ? LoopMode.one : LoopMode.off);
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
    _tts.stop();
    _textCtrl.dispose();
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
    dt = dt.myr;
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
                _modeSwitch(palette),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 24, 18, 22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: palette.hero,
                    ),
                  ),
                  child: _typeMode ? _typeStage(palette) : _voiceStage(palette),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    _typeMode
                        ? 'Keep it short: your name, your condition and what '
                              'you need.'
                        : 'Example: "My name is Aina. I have asthma and my '
                              'inhaler is in my bag. Please call my husband."',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.inkSoft,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Speak or Type: the one choice on the page.
  Widget _modeSwitch(HomePalette palette) {
    Widget segment(bool type, IconData icon, String label) {
      final on = _typeMode == type;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              _setMode(type);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 42,
              decoration: BoxDecoration(
                color: on ? palette.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(21),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: on ? Colors.white : palette.inkSoft,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: on ? Colors.white : palette.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: _isRecording ? 0.5 : 1,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            segment(false, Icons.mic_rounded, 'Record my voice'),
            segment(true, Icons.keyboard_rounded, 'Type to speak'),
          ],
        ),
      ),
    );
  }

  Widget _stageHeading(String title, String subtitle) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _voiceStage(HomePalette palette) {
    final hasRecording = _path != null;
    final accent = palette.hero.first;

    final String title;
    final String subtitle;
    if (_isRecording) {
      title = 'Recording…  $_timerLabel';
      subtitle = 'Tap the red button when you are done.';
    } else if (hasRecording) {
      title = 'Your message is ready';
      subtitle = _savedAt != null
          ? 'Saved ${_formatDateTime(_savedAt!)}'
          : 'Saved on this phone';
    } else {
      title = 'Record your message';
      subtitle =
          'Say your name, condition and anything responders need. '
          'It plays aloud when you cannot speak.';
    }

    return Column(
      children: [
        _stageHeading(title, subtitle),
        const SizedBox(height: 20),
        _Waveform(
          controller: _waveController,
          active: _isRecording || _isPlaying,
          recording: _isRecording,
        ),
        const SizedBox(height: 22),
        if (_isRecording || !hasRecording)
          _MainButton(
            icon: _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
            label: _isRecording ? 'Stop recording' : 'Tap to record',
            fill: _isRecording ? AppColors.urgencyRed : Colors.white,
            iconColor: _isRecording ? Colors.white : accent,
            onTap: _toggleRecord,
          )
        else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SideButton(
                icon: Icons.repeat_rounded,
                label: _repeat ? 'Repeat on' : 'Repeat',
                active: _repeat,
                accent: accent,
                onTap: () => _setRepeat(!_repeat),
              ),
              _MainButton(
                icon: _isPlaying
                    ? Icons.stop_rounded
                    : Icons.play_arrow_rounded,
                label: _isPlaying ? 'Stop' : 'Play aloud',
                fill: Colors.white,
                iconColor: accent,
                onTap: _togglePlay,
              ),
              _SideButton(
                icon: Icons.mic_rounded,
                label: 'Re-record',
                accent: accent,
                onTap: _toggleRecord,
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Delete message'),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white.withValues(alpha: 0.85),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _typeStage(HomePalette palette) {
    final accent = palette.hero.first;
    final hasText = _textCtrl.text.trim().isNotEmpty;

    return Column(
      children: [
        _stageHeading(
          _isSpeaking ? 'Reading aloud…' : 'Type what you want to say',
          'The phone speaks your words for you.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _textCtrl,
          minLines: 3,
          maxLines: 5,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          cursorColor: Colors.white,
          onChanged: (v) {
            setState(() {});
            _saveText(v);
          },
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            height: 1.4,
          ),
          decoration: InputDecoration(
            hintText: 'e.g. I cannot speak. My leg is injured. Please help.',
            hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 14,
            ),
            counterStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 11,
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.14),
            contentPadding: const EdgeInsets.all(14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SideButton(
              icon: Icons.repeat_rounded,
              label: _repeat ? 'Repeat on' : 'Repeat',
              active: _repeat,
              accent: accent,
              onTap: () => _setRepeat(!_repeat),
            ),
            _MainButton(
              icon: _isSpeaking
                  ? Icons.stop_rounded
                  : Icons.record_voice_over_rounded,
              label: _isSpeaking ? 'Stop' : 'Read aloud',
              fill: Colors.white,
              iconColor: accent,
              onTap: _isSpeaking || hasText ? _toggleSpeak : null,
            ),
            _SideButton(
              icon: Icons.backspace_outlined,
              label: 'Clear',
              accent: accent,
              onTap: hasText && !_isSpeaking
                  ? () {
                      _textCtrl.clear();
                      setState(() {});
                      _saveText('');
                    }
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}

/// The one big round action of the stage, with its name underneath.
class _MainButton extends StatelessWidget {
  const _MainButton({
    required this.icon,
    required this.label,
    required this.fill,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color fill;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  onTap!();
                },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: fill,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                    width: 6,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                ),
                child: Icon(icon, color: iconColor, size: 38),
              ),
              const SizedBox(height: 14),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A smaller round action beside the main one.
class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      toggled: active,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: SizedBox(
            width: 76,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 14),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.16),
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: active ? accent : Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: active ? 1 : 0.85),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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
                  ? math.sin(controller.value * math.pi * 2 + i * 0.4).abs() *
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
                      ? (recording ? AppColors.urgencyRedLight : Colors.white)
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
