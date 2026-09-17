import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/qr_action_button.dart';

class QRBottomSheet extends StatefulWidget {
  final AppUser user;
  final GlobalKey repaintKey;

  /// The encoded QR payload (compact JSON emergency profile).
  final String qrData;

  /// Whether the payload includes on-device medical info.
  final bool hasMedical;

  /// Blood type for the quick-glance chip (may be empty).
  final String bloodType;

  const QRBottomSheet({
    super.key,
    required this.user,
    required this.repaintKey,
    required this.qrData,
    this.hasMedical = false,
    this.bloodType = '',
  });

  @override
  State<QRBottomSheet> createState() => _QRBottomSheetState();
}

class _QRBottomSheetState extends State<QRBottomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowCtrl;

  @override
  void initState() {
    super.initState();
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _glowCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveQR() async {
    final boundary =
        widget.repaintKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 3);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return;

    final pngBytes = byteData.buffer.asUint8List();

    await ImageGallerySaverPlus.saveImage(
      pngBytes,
      name: 'profile_qr_${widget.user.email}',
    );

    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("QR saved to gallery")));
    }
  }

  Future<void> _shareQR() async {
    final boundary =
        widget.repaintKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 3);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return;

    final pngBytes = byteData.buffer.asUint8List();

    final dir = await getTemporaryDirectory();
    final file = await File('${dir.path}/profile_qr.png')
        .writeAsBytes(pngBytes);

    final params = ShareParams(
      text: 'Scan to view my profile!',
      files: [XFile(file.path)],
    );

    await SharePlus.instance.share(params);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: EdgeInsets.fromLTRB(24, 12, 24, MediaQuery.of(context).padding.bottom + 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          const SizedBox(height: 18),

          Text("Emergency Profile QR", style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            widget.hasMedical
                ? "Responders can scan this for your key details"
                : "Scan to share your profile",
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey),
          ),
          const SizedBox(height: 20),

          /// Glow + Hero QR
          AnimatedBuilder(
            animation: _glowCtrl,
            builder: (_, _) {
              return Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(
                        alpha: 0.2 + (_glowCtrl.value * 0.3),
                      ),
                      blurRadius: 40,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Hero(
                  tag: 'profile-qr',
                  child: RepaintBoundary(
                    key: widget.repaintKey,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: QrImageView(
                        data: widget.qrData,
                        size: 220,
                        backgroundColor: theme.colorScheme.primary,
                        eyeStyle: QrEyeStyle(
                          eyeShape: QrEyeShape.circle,
                          color: theme.colorScheme.onPrimary,
                        ),
                        dataModuleStyle: QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.circle,
                          color: theme.colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 15),

          /// Action buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              QrActionButton(
                icon: Icons.download,
                label: "Save",
                onTap: _saveQR,
              ),
              QrActionButton(
                icon: Icons.share,
                label: "Share",
                onTap: _shareQR,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
