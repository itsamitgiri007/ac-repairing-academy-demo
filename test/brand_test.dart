import 'package:ac_repairing_academy/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('login + iso badge render without overflow on a small phone', (t) async {
    t.view.physicalSize = const Size(320 * 3, 640 * 3);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: const [BrandMark(size: 132), IsoBadge(), BrandMark(size: 30)]))));
    await t.pumpAndSettle();
    expect(find.text('ISO 9001:2015 certified'), findsOneWidget);
    await t.tap(find.byType(IsoBadge));
    await t.pumpAndSettle();
    expect(find.text('ISO 9001:2015 certificate'), findsOneWidget);
  });
}
