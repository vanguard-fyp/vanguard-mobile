import 'package:flutter/material.dart';

import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/qr_bottom_sheet.dart';

void showProfileQR(BuildContext context, AppUser user) {
  final repaintKey = GlobalKey();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    builder: (_) {
      return QRBottomSheet(user: user, repaintKey: repaintKey);
    },
  );
}
