import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/presentation/views/legal/terms_privacy_page.dart';

void main() {
  testWidgets('terms and privacy are readable without signing in', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TermsPrivacyPage()));
    expect(find.text('Terms & Privacy Policy'), findsOneWidget);
    expect(find.text('1. Acceptance of Terms'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -1800));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
