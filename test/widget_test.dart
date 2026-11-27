import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doctor_appointment_app/main.dart';

void main() {
  testWidgets('Doctor Appointment home screen loads', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MainScreen()));

    expect(find.text('Find your doctor'), findsOneWidget);
  });
}
