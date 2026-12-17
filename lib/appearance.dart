import 'package:flutter/material.dart';

final appearance = ValueNotifier<Map<String, dynamic>>({});

class DetailColors extends ThemeExtension<DetailColors> {
  final List<Color> icons;
  final Color activity;
  const DetailColors(this.icons, this.activity);
  @override
  DetailColors copyWith({List<Color>? icons, Color? activity}) =>
      DetailColors(icons ?? this.icons, activity ?? this.activity);
  @override
  DetailColors lerp(DetailColors? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

ThemeData refuge(bool dark, bool contrast, Map<String, dynamic> p) {
  Color color(int light, int night) => Color(dark ? night : light);
  final ink = dark ? Colors.white : Colors.black,
      paper = dark ? Colors.black : Colors.white;
  final surface = contrast ? paper : color(0xffffffff, 0xff203330);
  final primary = contrast ? ink : color(0xff28665d, 0xff91d2bb);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: primary,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        surface: surface,
        onSurface: contrast ? ink : color(0xff293d45, 0xffe5efeb),
        onSurfaceVariant: contrast ? ink : color(0xff465d61, 0xffb0c5be),
        primary: primary,
        onPrimary: contrast ? paper : color(0xffffffff, 0xff152322),
        primaryContainer: contrast ? paper : color(0xffe1f1e9, 0xff294c43),
        onPrimaryContainer: contrast ? ink : color(0xff28665d, 0xffddf5ea),
        outline: contrast ? ink : color(0xff687c78, 0xff91aba4),
        error: contrast ? ink : color(0xffa33239, 0xffffb4ab),
      );
  final neutral = contrast || p['low'] == true || p['sat'] == 'Neutra';
  Color accent(Color c) => neutral
      ? scheme.onSurface
      : p['sat'] == 'Reduzida'
      ? Color.lerp(c, scheme.onSurface, .65)!
      : c;
  const title = TextStyle(
    fontSize: 24,
    height: 32 / 24,
    fontWeight: FontWeight.w700,
  );
  final border = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  final button = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
    enableFeedback: false,
    shape: WidgetStatePropertyAll(border),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: [
      DetailColors([
        accent(scheme.error),
        accent(color(0xff356481, 0xffa8c7da)),
        accent(primary),
      ], neutral || dark ? surface : scheme.primaryContainer),
    ],
    scaffoldBackgroundColor: contrast ? paper : color(0xfff8f9f6, 0xff152322),
    textTheme: const TextTheme(
      headlineMedium: title,
      headlineSmall: title,
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.4,
        fontWeight: FontWeight.w700,
      ),
      bodyMedium: TextStyle(fontSize: 16, height: 1.5),
      labelLarge: TextStyle(
        fontSize: 16,
        height: 1.5,
        fontWeight: FontWeight.w600,
      ),
      bodySmall: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w500,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    iconButtonTheme: IconButtonThemeData(style: button),
    inputDecorationTheme: InputDecorationTheme(
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: scheme.onSurface,
    ),
  );
}

class AppearancePage extends StatelessWidget {
  final ValueChanged<Map<String, dynamic>> update;
  const AppearancePage(this.update, {super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: appearance,
    builder: (context, p, _) {
      Widget choice(String title, String key, List<String> values) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          key: ValueKey('$key-${p[key]}'),
          initialValue: p[key] ?? values.first,
          decoration: InputDecoration(labelText: title),
          isExpanded: true,
          items: [
            for (final s in values) DropdownMenuItem(value: s, child: Text(s)),
          ],
          onChanged: (v) => update({...p, key: v}),
        ),
      );
      Widget toggle(String title, String key) => SwitchListTile(
        title: Text(title),
        value: p[key] == true,
        onChanged: (v) => update({...p, key: v}),
      );
      return Scaffold(
        appBar: AppBar(title: const Text('Aparência e acessibilidade')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              choice('Tema', 'theme', ['Sistema', 'Claro', 'Escuro']),
              toggle('Baixa estimulação', 'low'),
              choice('Saturação dos detalhes', 'sat', [
                'Normal',
                'Reduzida',
                'Neutra',
              ]),
              choice('Alto contraste', 'contrast', [
                'Sistema',
                'Ativado',
                'Desativado',
              ]),
              toggle('Reduzir movimento adicional', 'motion'),
              toggle('Sons ao responder', 'sound'),
              toggle('Vibração ao responder', 'vibration'),
              choice('Ampliação adicional', 'scale', [
                'Sistema',
                '125%',
                '150%',
                '200%',
              ]),
              OutlinedButton(
                onPressed: () async {
                  final restore = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Restaurar padrão?'),
                      content: const Text(
                        'Tema, contraste, movimento e texto seguirão o sistema. A saturação voltará ao normal. Baixa estimulação, sons e vibrações ficarão desligados.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Restaurar padrão'),
                        ),
                      ],
                    ),
                  );
                  if (restore == true) update({});
                },
                child: const Text('Restaurar padrão'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class ExtraScale extends TextScaler {
  final TextScaler base;
  final double factor;
  const ExtraScale(this.base, this.factor);
  @override
  double scale(double size) => base.scale(size) * factor;
  @override
  double get textScaleFactor => scale(14) / 14;
}
