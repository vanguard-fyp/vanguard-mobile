import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/core/utils/phone_formatter.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/service/emergency_contact/emergency_contact_service.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_bottom_sheet.dart';

Future<void> _pump(WidgetTester tester, {EmergencyContact? contact}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => HomeCubit()),
      BlocProvider(create: (_) => EmergencyContactsCubit(EmergencyContactService())),
    ],
    child: MaterialApp(home: Scaffold(body: AddEditContactSheet(contact: contact))),
  ));
  await tester.pumpAndSettle();
}

Finder get _phoneField => find.widgetWithText(TextField, 'Phone Number');
Finder get _saveButton => find.widgetWithText(FilledButton, 'Add Contact');
String _phoneText(WidgetTester tester) => tester.widget<TextField>(_phoneField).controller!.text;

void main() {
  testWidgets('typing is formatted like the rest of the app', (tester) async {
    await _pump(tester);
    await tester.enterText(_phoneField, '0123456789');
    expect(_phoneText(tester), '+60-12-345 6789');
  });

  testWidgets('editing an old contact shows its number formatted', (tester) async {
    await _pump(
      tester,
      contact: EmergencyContact(id: '1', name: 'Mum', phoneNumber: '0123456789', relationship: 'Parent'),
    );
    expect(_phoneText(tester), '+60-12-345 6789');
  });

  testWidgets('an incomplete number cannot be saved and shows the error', (tester) async {
    await _pump(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Full Name'), 'Ali');
    await tester.enterText(_phoneField, '012345');
    await tester.pump();
    expect(tester.widget<FilledButton>(_saveButton).onPressed, isNull);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Enter a valid Malaysian number'), findsOneWidget);

    await tester.enterText(_phoneField, '0123456789');
    await tester.pump();
    expect(find.text('Enter a valid Malaysian number'), findsNothing);
    expect(tester.widget<FilledButton>(_saveButton).onPressed, isNotNull);
  });

  test('displayPhone formats valid numbers and leaves others alone', () {
    expect(displayPhone('0123456789'), '+60-12-345 6789');
    expect(displayPhone('+60123456789'), '+60-12-345 6789');
    expect(displayPhone('+44 20 7946 0958'), '+44 20 7946 0958');
  });
}
