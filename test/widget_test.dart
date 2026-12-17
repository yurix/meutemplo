import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_templo/main.dart';

void main() {
  testWidgets('Cadastro exige nome e nascimento', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ProfileForm()));
    await tester.enterText(find.byType(TextField), 'Ana');
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });
}
