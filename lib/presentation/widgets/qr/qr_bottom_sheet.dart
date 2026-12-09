import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/medical_id_card.dart';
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
  // RepaintBoundary that "Save image" captures, and the card it holds.
  final _captureKey = GlobalKey();
  final _flipKey = GlobalKey<FlippableMedicalIdCardState>();
  bool _emergency = true;
  bool _busy = false;

  EmergencyIdData get d => widget.data;

  Future<Uint8List?> _cardPng() async {
    final boundary =
        _captureKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes?.buffer.asUint8List();
  }

  Future<void> _save() async {
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      await _flipKey.currentState?.showFace(back: true);
      await WidgetsBinding.instance.endOfFrame;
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
    final card = MedicalIdCardData.fromProfile(
      medical: d.medical,
      user: d.user,
      contacts: d.contacts,
    );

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

              // The Medical ID card: opens on its QR side, swipe or tap to
              // turn it over. Also what "Save image" captures.
              RepaintBoundary(
                key: _captureKey,
                child: FlippableMedicalIdCard(
                  key: _flipKey,
                  initiallyBack: true,
                  front: MedicalIdCardFront(data: card),
                  back: MedicalIdCardBack(data: card),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.swipe_rounded, size: 18, color: palette.inkSoft),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Swipe or tap the card to turn it over',
                      style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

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
