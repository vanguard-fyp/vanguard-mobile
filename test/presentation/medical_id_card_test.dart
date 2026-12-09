import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/data/model/user/app_user.dart';
import 'package:vanguard_mobile/data/model/user/medical_info.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/medical_id_card.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/profile_qr.dart';
import 'package:vanguard_mobile/presentation/widgets/qr/qr_bottom_sheet.dart';

void main() {
  testWidgets('front shows only the name and a red blood type', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: MedicalIdCardFront(
              data: MedicalIdCardData.fromProfile(
                medical: const MedicalInfo(
                  fullName: 'Siti Aminah',
                  bloodType: 'B-',
                  conditions: 'Asthma',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('SITI AMINAH'), findsOneWidget);
    // Health details are not printed on the card.
    for (final label in ['ALLERGIES', 'CONDITIONS', 'MEDICATIONS', 'NOTE']) {
      expect(find.text(label), findsNothing);
    }
    expect(find.text('Asthma'), findsNothing);
    expect(find.textContaining('VG '), findsNothing);
    expect(find.text('UPDATED'), findsNothing);
    expect(find.text('BLOOD TYPE'), findsNothing);
    expect(find.byIcon(Icons.water_drop_rounded), findsOneWidget);

    // Blood type is red text directly under the name, smaller than it.
    final bloodText = tester.widget<Text>(find.text('B-'));
    expect(bloodText.style?.color, AppColors.bloodTypeOnNavy);
    expect(bloodText.style!.fontSize!, greaterThanOrEqualTo(14));
    final nameText = tester.widget<Text>(find.text('SITI AMINAH'));
    expect(bloodText.style!.fontSize!, lessThan(nameText.style!.fontSize!));
    final blood = tester.getRect(find.text('B-'));
    final name = tester.getRect(find.text('SITI AMINAH'));
    expect(blood.top, greaterThanOrEqualTo(name.bottom));
  });

  testWidgets('a long full name is shown in full, not cut to one word', (
    tester,
  ) async {
    const full = 'Nurul Ain binti Mohd Abdul Rahman';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: MedicalIdCardFront(
              data: MedicalIdCardData.fromProfile(
                medical: const MedicalInfo(fullName: full, bloodType: 'O+'),
              ),
            ),
          ),
        ),
      ),
    );
    final finder = find.text(full.toUpperCase());
    expect(finder, findsOneWidget);
    // The rendered paragraph holds every word: nothing was ellipsised.
    final paragraph = tester.renderObject<RenderParagraph>(finder);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long allergies and name fit the front without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: SizedBox(
              width: 320,
              child: MedicalIdCardFront(
                data: MedicalIdCardData.fromProfile(
                  medical: const MedicalInfo(
                    fullName: 'Nurul Ain binti Mohd Abdul Rahman Shahrizal',
                    bloodType: 'AB-',
                    allergies:
                        'Penicillin, sulfa drugs, peanuts, shellfish, latex, '
                        'bee stings, aspirin and ibuprofen',
                    conditions: 'Type 1 diabetes, asthma, hypertension',
                    medications: 'Insulin glargine, salbutamol inhaler',
                    emergencyNote: 'Carries glucose tablets in left pocket',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  group('Emergency ID sheet', () {
    final data = EmergencyIdData(
      user: AppUser(
        id: 'u1',
        email: 'siti@example.com',
        displayName: 'Siti',
        role: 'citizen',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      name: 'Siti Aminah',
      medical: const MedicalInfo(fullName: 'Siti Aminah', bloodType: 'O+'),
      contacts: const [],
    );

    Future<void> pumpSheet(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: QRBottomSheet(data: data)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the Medical ID card on its QR side', (tester) async {
      await pumpSheet(tester);
      expect(find.text('Emergency ID'), findsOneWidget);
      expect(find.byType(FlippableMedicalIdCard), findsOneWidget);
      expect(find.text('IN CASE OF EMERGENCY'), findsOneWidget);
      expect(
        find.text('Swipe or tap the card to turn it over'),
        findsOneWidget,
      );
      expect(find.text('Save image'), findsOneWidget);
      expect(find.text('Share contact'), findsOneWidget);
    });

    testWidgets('tapping the card turns it to the name side', (tester) async {
      await pumpSheet(tester);
      await tester.tap(find.byType(FlippableMedicalIdCard));
      await tester.pumpAndSettle();
      expect(find.text('SITI AMINAH'), findsOneWidget);
      expect(find.text('IN CASE OF EMERGENCY'), findsNothing);
    });

    testWidgets('a sideways swipe turns the card over', (tester) async {
      await pumpSheet(tester);
      await tester.fling(
        find.byType(FlippableMedicalIdCard),
        const Offset(-260, 0),
        1500,
      );
      await tester.pumpAndSettle();
      expect(find.text('SITI AMINAH'), findsOneWidget);
    });
  });
}
