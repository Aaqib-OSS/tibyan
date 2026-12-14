import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/ui/look_tile.dart';

void main() {
  // In English the settings card read «Adhan settings، Prayer times».
  testWidgets('a tile joins title and hint with the language comma', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Widget tile(String title, String hint) => MaterialApp(
      home: Scaffold(
        body: LookTile(
          icon: Icons.mosque,
          title: title,
          hint: hint,
          onTap: () {},
        ),
      ),
    );
    await tester.pumpWidget(tile('Adhan settings', 'Prayer times'));
    expect(
      find.bySemanticsLabel('Adhan settings, Prayer times'),
      findsOneWidget,
    );
    await tester.pumpWidget(tile('إعدادات الأذان', 'مواقيت الصلاة'));
    expect(
      find.bySemanticsLabel('إعدادات الأذان، مواقيت الصلاة'),
      findsOneWidget,
    );
    handle.dispose();
  });
}
