import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_templo/main.dart';
import 'package:meu_templo/appearance.dart';

void main() {
  testWidgets(
    'Perfil existente, preferências e questionário em 320 dp a 200%',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('refugio-test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/perfis.json');
      file.writeAsStringSync(
        jsonEncode([
          {
            'nome': 'Perfil fictício',
            'nascimento': '2000-01-01',
            'aparencia': {'low': true},
            'avaliacoes': [
              {
                'tipo': 'avd',
                'inicio': '2026-12-14',
                'fim': null,
                'cursor': 0,
                'answers': {},
                'trash': false,
              },
            ],
          },
        ]),
      );
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: refuge(false, false, {}),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(2)),
            child: w!,
          ),
          home: Home(storageDirectory: dir),
        ),
      );
      for (
        var i = 0;
        i < 40 && find.text('Perfil fictício').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      await tester.tap(find.text('Perfil fictício'));
      await tester.pump();
      expect(appearance.value['low'], true);
      final assessment = find.text('Atividades de vida diária');
      await tester.ensureVisible(assessment);
      await tester.tap(assessment);
      await tester.pump();
      for (final label in ['Não', 'Parcialmente', 'Sim']) {
        await tester.ensureVisible(find.text(label));
        expect(find.text(label), findsOneWidget);
      }
      await tester.dragUntilVisible(
        find.text('Sim').hitTestable(),
        find.byType(ListView),
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sim'));
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        if (file.readAsStringSync().contains('Sim')) break;
      }
      final saved = jsonDecode(file.readAsStringSync());
      expect(saved[0]['avaliacoes'][0]['answers']['0']['value'], 'Sim');
      expect(tester.takeException(), isNull);
    },
  );
}
