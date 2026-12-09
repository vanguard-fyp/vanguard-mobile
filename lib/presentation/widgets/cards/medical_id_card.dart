import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/data/model/user/medical_info.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/profile_qr.dart';

/// Everything printed on the virtual Medical ID card, front and back.
class MedicalIdCardData {
  const MedicalIdCardData({
    required this.name,
    required this.bloodType,
    required this.allergies,
    required this.conditions,
    required this.medications,
    required this.note,
    this.iceName,
    this.iceRelationship,
    this.icePhone,
    this.ownPhone,
    this.qrData,
  });

  /// Builds the card from the saved profile, the signed-in user and their
  /// emergency contacts. The QR reuses the Emergency ID vCard payload.
  factory MedicalIdCardData.fromProfile({
    required MedicalInfo medical,
    AppUser? user,
    List<EmergencyContact> contacts = const [],
  }) {
    final name = medical.fullName.isNotEmpty
        ? medical.fullName
        : (user?.displayNameOrEmail ?? '');
    final ice = contacts.isNotEmpty ? contacts.first : null;
    final phone = user?.phone?.trim() ?? '';
    return MedicalIdCardData(
      name: name,
      bloodType: medical.bloodType,
      allergies: medical.allergies,
      conditions: medical.conditions,
      medications: medical.medications,
      note: medical.emergencyNote,
      iceName: ice?.name.trim(),
      iceRelationship: ice?.relationship.trim(),
      icePhone: ice?.phoneNumber.trim(),
      ownPhone: phone.isEmpty ? null : phone,
      qrData: user == null
          ? null
          : EmergencyIdData(
              user: user,
              name: name,
              medical: medical,
              contacts: contacts,
            ).vCard(emergency: true),
    );
  }

  final String name;
  final String bloodType;
  final String allergies;
  final String conditions;
  final String medications;
  final String note;
  final String? iceName;
  final String? iceRelationship;
  final String? icePhone;
  final String? ownPhone;
  final String? qrData;
}

// Cards are laid out on a fixed ISO ID-1 canvas and scaled with FittedBox,
// so text never reflows or overflows whatever width the card is given.
const double _cardW = 340;
const double _cardH = _cardW / 1.586;

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child, this.watermark = true});

  final Widget child;
  final bool watermark;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = dark
        ? const [Color(0xFF203459), Color(0xFF2D4A80)]
        : const [AppColors.heroNavy, AppColors.heroNavyLift];

    return AspectRatio(
      aspectRatio: 1.586,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.heroNavy.withValues(alpha: 0.28),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: FittedBox(
            fit: BoxFit.contain,
            // The card scales as one printed object; text inside it must
            // not reflow with the system font size or it would overflow.
            child: MediaQuery.withNoTextScaling(
              child: SizedBox(
                width: _cardW,
                height: _cardH,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: colors,
                          ),
                        ),
                      ),
                    ),
                    // Soft sheen discs, like a printed bank card.
                    Positioned(
                      right: -70,
                      top: -90,
                      child: _Disc(size: 230, alpha: 0.07),
                    ),
                    Positioned(
                      left: -60,
                      bottom: -110,
                      child: _Disc(size: 200, alpha: 0.05),
                    ),
                    if (watermark)
                      Positioned(
                        right: -18,
                        bottom: -26,
                        child: Icon(
                          Icons.local_hospital_rounded,
                          size: 150,
                          color: Colors.white.withValues(alpha: 0.05),
                        ),
                      ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.10),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: alpha),
    ),
  );
}

TextStyle _tiny([double alpha = 0.62]) => TextStyle(
  fontSize: 7.5,
  fontWeight: FontWeight.w700,
  letterSpacing: 1.3,
  color: Colors.white.withValues(alpha: alpha),
);

/// Front: who this is and their blood type. Health details live in full
/// in the page list, so nothing is truncated or repeated here.
class MedicalIdCardFront extends StatelessWidget {
  const MedicalIdCardFront({super.key, required this.data});

  final MedicalIdCardData data;

  @override
  Widget build(BuildContext context) {
    final blood = data.bloodType;
    return _CardShell(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Text(
                  'MEDICAL ID',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.2,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                Container(
                  width: 26,
                  height: 26,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Image.asset(
                    'assets/logo/vanguard_512_logo.png',
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
            // Name sits at the foot of the card, where a bank card prints
            // the cardholder, and may wrap to a second line; the blood type
            // sits underneath in red.
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _NameText(
                  data.name.isNotEmpty
                      ? data.name.toUpperCase()
                      : 'ADD YOUR NAME',
                ),
                const SizedBox(height: 6),
                Semantics(
                  label: blood.isEmpty
                      ? 'Blood type not set'
                      : 'Blood type $blood',
                  excludeSemantics: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.water_drop_rounded,
                        size: 13,
                        color: AppColors.bloodTypeOnNavy,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        blood.isNotEmpty ? blood : '—',
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.0,
                          fontWeight: FontWeight.w800,
                          color: AppColors.bloodTypeOnNavy,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The cardholder name: large by default, stepping down only as far as
/// needed so the full name always fits on at most two lines.
class _NameText extends StatelessWidget {
  const _NameText(this.name);

  final String name;

  static const _sizes = [18.0, 16.0, 14.5];

  TextStyle _style(double size) => TextStyle(
    fontSize: size,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.0,
    color: Colors.white,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        var style = _style(_sizes.last);
        for (final size in _sizes) {
          final painter = TextPainter(
            text: TextSpan(text: name, style: _style(size)),
            maxLines: 2,
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: constraints.maxWidth);
          final fits = !painter.didExceedMaxLines;
          painter.dispose();
          if (fits) {
            style = _style(size);
            break;
          }
        }
        return Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}

/// Back: scannable details and who to call.
class MedicalIdCardBack extends StatelessWidget {
  const MedicalIdCardBack({super.key, required this.data});

  final MedicalIdCardData data;

  @override
  Widget build(BuildContext context) {
    final iceName = data.iceName ?? '';
    final rel = data.iceRelationship ?? '';
    final note = data.note.trim();

    return _CardShell(
      watermark: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 14),
          // "Magnetic stripe".
          Container(height: 30, color: Colors.black.withValues(alpha: 0.55)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: data.qrData == null
                      ? const Icon(
                          Icons.qr_code_2_rounded,
                          size: 60,
                          color: AppColors.heroNavy,
                        )
                      : QrImageView(
                          data: data.qrData!,
                          padding: EdgeInsets.zero,
                          backgroundColor: Colors.white,
                          errorCorrectionLevel: QrErrorCorrectLevel.L,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: AppColors.heroNavy,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: AppColors.heroNavy,
                          ),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('IN CASE OF EMERGENCY', style: _tiny(0.7)),
                      const SizedBox(height: 4),
                      Text(
                        iceName.isEmpty
                            ? 'No emergency contact'
                            : rel.isEmpty
                            ? iceName
                            : '$iceName · $rel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      if ((data.icePhone ?? '').isNotEmpty)
                        Text(
                          data.icePhone!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text('MY PHONE', style: _tiny(0.7)),
                      const SizedBox(height: 3),
                      Text(
                        data.ownPhone ?? 'Not set',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // "Signature strip" carries the note for responders.
          Container(
            height: 24,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              note.isEmpty ? 'Scan QR for full medical details' : note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontStyle: FontStyle.italic,
                color: AppColors.heroNavy,
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text('Stored on this device · Vanguard', style: _tiny(0.5)),
          ),
        ],
      ),
    );
  }
}

/// A card that turns over in place: swipe sideways to rotate it in 3D, tap
/// to flip it. Release springs it flat onto the nearest face.
///
/// Only horizontal drags are claimed, so a parent list still scrolls
/// vertically. Where the finger sits vertically adds a little tilt, and a
/// light glare slides across the face while it turns. Control it from
/// outside through a `GlobalKey<FlippableMedicalIdCardState>`.
class FlippableMedicalIdCard extends StatefulWidget {
  const FlippableMedicalIdCard({
    super.key,
    required this.front,
    required this.back,
    this.onFaceChanged,
    this.peekOnMount = false,
    this.initiallyBack = false,
  });

  final Widget front;
  final Widget back;
  final ValueChanged<bool>? onFaceChanged;

  /// Turns the card a little and back once, shortly after it appears, to
  /// show that it rotates. Skipped when the platform asks for less motion.
  final bool peekOnMount;

  /// Opens with the back (QR side) facing up. Skips the peek.
  final bool initiallyBack;

  @override
  State<FlippableMedicalIdCard> createState() => FlippableMedicalIdCardState();
}

class FlippableMedicalIdCardState extends State<FlippableMedicalIdCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  )..addListener(_tick);

  double _rotX = 0;
  double _rotY = 0;
  double _fromX = 0;
  double _fromY = 0;
  double _toY = 0;
  bool _peeking = false;
  bool _showingBack = false;
  bool _peekScheduled = false;
  double _dragStartFace = 0;

  /// Whether the back of the card is currently facing the user.
  bool get showingBack => _showingBack;

  bool get _backVisible => math.cos(_rotY) < 0;

  @override
  void initState() {
    super.initState();
    if (widget.initiallyBack) {
      _rotY = math.pi;
      _showingBack = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.peekOnMount && !_peekScheduled) {
      _peekScheduled = true;
      if (!MediaQuery.of(context).disableAnimations) {
        Future.delayed(const Duration(milliseconds: 650), () {
          if (!mounted || _ctrl.isAnimating || _rotY != 0) return;
          _peeking = true;
          _ctrl.duration = const Duration(milliseconds: 1100);
          _ctrl.forward(from: 0).whenComplete(() {
            _peeking = false;
            _ctrl.duration = const Duration(milliseconds: 560);
          });
        });
      }
    }
  }

  void _tick() {
    if (_peeking) {
      // A single soft swing: out to ~26°, back to flat.
      final s = math.sin(_ctrl.value * math.pi);
      _set(x: -0.08 * s, y: 0.46 * s * (1 - _ctrl.value * 0.15));
      return;
    }
    final t = Curves.easeOutBack.transform(_ctrl.value);
    _set(x: _fromX * (1 - _ctrl.value), y: _fromY + (_toY - _fromY) * t);
  }

  void _set({required double x, required double y}) {
    setState(() {
      _rotX = x;
      _rotY = y;
    });
    final back = _backVisible;
    if (back != _showingBack) {
      _showingBack = back;
      HapticFeedback.selectionClick();
      widget.onFaceChanged?.call(back);
    }
  }

  Future<void> _animateTo(double targetY) {
    _peeking = false;
    _fromX = _rotX;
    _fromY = _rotY;
    _toY = targetY;
    _ctrl.duration = const Duration(milliseconds: 560);
    return _ctrl.forward(from: 0).orCancel.catchError((_) {});
  }

  double get _nearestFace => (_rotY / math.pi).round() * math.pi;

  /// Turns the card over to the other face.
  Future<void> flip() => _animateTo(_nearestFace + math.pi);

  /// Shows [back] or the front, turning the short way round.
  Future<void> showFace({required bool back}) async {
    if (back != _showingBack) await flip();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final h = context.size?.height ?? 1;
    final tilt = ((d.localPosition.dy / h) - 0.5) * -0.5;
    _set(
      x: tilt.clamp(-0.28, 0.28),
      y: _rotY + (d.primaryDelta ?? d.delta.dx) * 0.0105,
    );
  }

  void _onDragEnd(DragEndDetails d) {
    // Settle at most one face away from where the drag began, so a hard
    // fling never spins a full turn and lands back on the same side.
    final v = d.primaryVelocity ?? 0;
    final moved = _rotY - _dragStartFace;
    double target;
    if (moved.abs() > math.pi) {
      target = _nearestFace;
    } else if (v.abs() > 700) {
      target = _dragStartFace + v.sign * math.pi;
    } else if (moved.abs() > math.pi / 2) {
      target = _dragStartFace + moved.sign * math.pi;
    } else {
      target = _dragStartFace;
    }
    _animateTo(target);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(_rotX)
      ..rotateY(_rotY);

    // Angle of the visible face away from flat, in (-π/2, π/2].
    final a = math.atan2(math.sin(_rotY), math.cos(_rotY).abs());
    final glare = ((a.abs() + _rotX.abs()) * 2.6).clamp(0.0, 1.0);
    final face = _backVisible
        ? Transform(
            alignment: Alignment.center,
            transform: Matrix4.rotationY(math.pi),
            child: widget.back,
          )
        : widget.front;

    return Semantics(
      button: true,
      label: _showingBack ? 'Medical ID card, back' : 'Medical ID card, front',
      hint: 'Double tap to turn the card over',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: flip,
        onHorizontalDragStart: (_) {
          _peeking = false;
          _ctrl.stop();
          _dragStartFace = _nearestFace;
        },
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        child: Transform(
          alignment: Alignment.center,
          transform: matrix,
          child: Stack(
            children: [
              face,
              if (glare > 0.01)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Opacity(
                        opacity: glare,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(-1.2 - a * 2.4, -1),
                              end: Alignment(1.2 - a * 2.4, 1),
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: 0.20),
                                Colors.white.withValues(alpha: 0),
                              ],
                              stops: const [0.3, 0.5, 0.7],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
