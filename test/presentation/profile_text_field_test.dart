import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/core/utils/phone_formatter.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/profile_text_field.dart';

void main() {
  Future<TextEditingController> pumpPhone(WidgetTester tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfileTextField(
          controller: controller,
          label: 'Phone Number',
          icon: Icons.phone_outlined,
          isRequired: true,
          inputFormatters: [MalaysianPhoneFormatter()],
        ),
      ),
    ));
    return controller;
  }

  testWidgets('phone input is formatted as the user types', (tester) async {
    final controller = await pumpPhone(tester);
    await tester.enterText(find.byType(TextFormField), '0123456789');
    expect(controller.text, '+60-12-345 6789');
  });

  testWidgets('required label shows a red asterisk', (tester) async {
    await pumpPhone(tester);
    final label = tester.widget<Text>(find.byWidgetPredicate(
      (w) => w is Text && w.textSpan?.toPlainText() == 'Phone Number *',
    ));
    final star = (label.textSpan! as TextSpan).children!.single as TextSpan;
    final context = tester.element(find.byType(ProfileTextField));
    expect(star.text, ' *');
    expect(star.style?.color, Theme.of(context).colorScheme.error);
  });
}
