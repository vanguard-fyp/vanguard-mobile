import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/profile_qr.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

/// Emergency ID: a scannable card that identifies the person and tells a
/// responder who to call.
///
/// * Emergency ID – contact + medical summary + emergency contacts (as
///   labelled numbers), for responders.
/// * Contact card – just name, phone and email, for everyday sharing.
///
/// The QR is dark-on-white with square modules so every phone camera reads it
/// and offers "Add to contacts". Share sends a .vcf that imports directly;
/// Save stores the whole card as an image (handy as a lock-screen wallpaper).
class QRBottomSheet extends StatefulWidget {
  const QRBottomSheet({super.key, required this.data});

  final EmergencyIdData data;

  @override
  State<QRBottomSheet> createState() => _QRBottomSheetState();
}

class _QRBottomSheetState extends State<QRBottomSheet> {
  final _cardKey = GlobalKey();
  bool _emergency = true;
  bool _busy = false;

  EmergencyIdData get d => widget.data;

  Future<Uint8List?> _cardPng() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes?.buffer.asUint8List();
  }

  Future<void> _save() async {
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final png = await _cardPng();
      if (png == null) return;
      await ImageGallerySaverPlus.saveImage(png, name: 'vanguard_emergency_id');
      if (mounted) {
        showCustomSnackbar(
          context,
          'Saved to your gallery. Tip: set it as your lock screen.',
        );
      }
    } catch (_) {
      if (mounted) {
        showCustomSnackbar(context, 'Could not save the image.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareContact() async {
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final dir = await getTemporaryDirectory();
      final safe = d.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final file = await File(
        '${dir.path}/${safe.isEmpty ? 'contact' : safe}.vcf',
      ).writeAsString(d.vCard(emergency: _emergency));
      await SharePlus.instance.share(
        ShareParams(
          text: _emergency
              ? 'My emergency contact card (open to add to Contacts).'
              : 'My contact card (open to add to Contacts).',
          files: [XFile(file.path, mimeType: 'text/x-vcard')],
        ),
      );
    } catch (_) {
      if (mounted) {
        showCustomSnackbar(
          context,
          'Could not share right now.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return Container(
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.inkSoft.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Emergency ID',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Scan with any phone camera to save these details as a '
                'contact.',
                style: TextStyle(fontSize: 13, color: palette.inkSoft),
              ),
              const SizedBox(height: 14),

              // The card (also what "Save image" captures).
              RepaintBoundary(
                key: _cardKey,
                child: _IdCard(data: d, emergency: _emergency),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _save,
                      icon: const Icon(Icons.download_rounded, size: 20),
                      label: const Text(
                        'Save image',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.discIcon,
                        side: BorderSide(color: palette.discIcon),
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _shareContact,
                      icon: const Icon(
                        Icons.person_add_alt_1_rounded,
                        size: 20,
                      ),
                      label: const Text(
                        'Share contact',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The identity card itself: who this is, at a glance, plus the code.
class _IdCard extends StatelessWidget {
  const _IdCard({required this.data, required this.emergency});

  final EmergencyIdData data;
  final bool emergency;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final photo = data.user.profileLink;
    final blood = data.medical.bloodType;
    final initial = data.name.trim().isEmpty
        ? '?'
        : data.name.trim()[0].toUpperCase();

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Navy band: name, phone, blood type.
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: palette.hero,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  backgroundImage: photo != null && photo.isNotEmpty
                      ? NetworkImage(photo)
                      : null,
                  child: photo == null || photo.isEmpty
                      ? Text(
                          initial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        emergency ? 'EMERGENCY ID' : 'CONTACT',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                        ),
                      ),
                      Text(
                        data.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (data.phone != null)
                        Text(
                          data.phone!,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 12.5,
                          ),
                        ),
                    ],
                  ),
                ),
                if (emergency && blood.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.urgencyRed,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.bloodtype_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        Text(
                          blood,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          // The code: dark squares on white, quiet zone, for reliable scans.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: QrImageView(
                data: data.vCard(emergency: emergency),
                size: 210,
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.M,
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
          ),
        ],
      ),
    );
  }
}

class _IncludedChip extends StatelessWidget {
  const _IncludedChip({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final aid = AppTint.of(context, AppTone.aid);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: ok ? aid.bg : palette.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_rounded : Icons.remove_rounded,
            size: 13,
            color: ok ? aid.ink : palette.inkSoft,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: ok ? aid.ink : palette.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}
