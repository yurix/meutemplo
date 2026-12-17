import 'dart:convert';
import 'dart:io';
import 'appearance.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';

typedef Data = Map<String, dynamic>;
String today() => DateTime.now().toIso8601String().substring(0, 10);
String display(String iso) => iso.split('-').reversed.join('/');
void main() => runApp(
  ValueListenableBuilder(
    valueListenable: appearance,
    builder: (context, p, _) {
      return MediaQuery.fromView(
        view: View.of(context),
        child: Builder(
          builder: (context) {
            final system = MediaQuery.of(context);
            final dark =
                p['theme'] == 'Escuro' ||
                (p['theme'] != 'Claro' &&
                    system.platformBrightness == Brightness.dark);
            final contrast =
                p['contrast'] == 'Ativado' ||
                (p['contrast'] != 'Desativado' && system.highContrast);
            final reduced =
                system.disableAnimations ||
                p['motion'] == true ||
                p['low'] == true;
            return MaterialApp(
              title: 'Meu Templo',
              debugShowCheckedModeBanner: false,
              locale: const Locale('pt', 'BR'),
              supportedLocales: const [Locale('pt', 'BR')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: refuge(dark, contrast, p),
              themeAnimationDuration: Duration.zero,
              builder: (c, child) {
                final m = MediaQuery.of(c);
                final factor =
                    (int.tryParse(
                          (p['scale'] ?? '').toString().replaceAll('%', ''),
                        ) ??
                        100) /
                    100;
                return MediaQuery(
                  data: m.copyWith(
                    disableAnimations: reduced,
                    highContrast: contrast,
                    textScaler: ExtraScale(m.textScaler, factor),
                  ),
                  child: child!,
                );
              },
              home: const Home(),
            );
          },
        ),
      );
    },
  ),
);

class Home extends StatefulWidget {
  final Directory? storageDirectory;
  const Home({super.key, this.storageDirectory});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late File store;
  List profiles = [];
  List<Data> questions = [];
  List instructions = [];
  Data? person, assessment;
  bool loaded = false, trash = false;
  String? error;
  int index = 0;
  Future<void> pending = Future.value();
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final template = jsonDecode(
        await rootBundle.loadString('assets/checklist_avd.json'),
      );
      instructions = template['instrucoes'];
      questions = [
        for (final activity in template['atividades'])
          for (final step in activity['etapas'])
            {...step, 'activity': activity['nome']},
      ];
      store = File(
        '${(widget.storageDirectory ?? await getApplicationDocumentsDirectory()).path}/perfis.json',
      );
      if (await store.exists()) {
        profiles = jsonDecode(await store.readAsString());
      }
      setState(() => loaded = true);
    } catch (e) {
      setState(() => error = 'Falha ao carregar os dados: $e');
    }
  }

  void save() {
    final snapshot = jsonEncode(profiles);
    setState(() {});
    pending = pending
        .then((_) async {
          final tmp = File('${store.path}.tmp');
          await tmp.writeAsString(snapshot, flush: true);
          await tmp.rename(store.path);
        })
        .catchError((Object e) {
          if (mounted) setState(() => error = 'Falha ao salvar: $e');
        });
  }

  void back() {
    setState(() {
      if (assessment != null) {
        assessment = null;
      } else if (trash) {
        trash = false;
      } else {
        person = null;
        appearance.value = {};
      }
    });
  }

  Future<void> addPerson() async {
    final profile = await Navigator.push<Data>(
      context,
      MaterialPageRoute(builder: (_) => const ProfileForm()),
    );
    if (profile != null) {
      profiles.add(profile);
      save();
    }
  }

  Future<void> start() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Avaliação de vida diária'),
        content: SingleChildScrollView(child: Text(instructions.join('\n\n'))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Iniciar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    assessment = {
      'tipo': 'avd',
      'inicio': today(),
      'fim': null,
      'answers': {},
      'trash': false,
      'cursor': 0,
    };
    person!['avaliacoes'].insert(0, assessment);
    index = 0;
    save();
  }

  Map get answers => assessment!['answers'];
  void move(int next) {
    index = next;
    assessment!['cursor'] = index;
    save();
  }

  Future<void> respond(String value) async {
    final p = appearance.value;
    if (p['low'] != true) {
      if (p['sound'] == true) SystemSound.play(SystemSoundType.click);
      if (p['vibration'] == true) HapticFeedback.selectionClick();
    }
    Data result = {'value': value};
    if (value != 'Sim') {
      final previous = answers['$index'];
      final detail = await Navigator.push<Data>(
        context,
        MaterialPageRoute(
          builder: (_) => Detail(
            value,
            previous?['value'] == value ? previous : null,
            question: questions[index]['descricao'],
            profile: person!['nome'],
          ),
        ),
      );
      if (detail == null) return;
      result.addAll(detail);
    }
    answers['$index'] = result;
    final next = List.generate(
      questions.length,
      (i) => (index + i + 1) % questions.length,
    ).firstWhere((i) => !answers.containsKey('$i'), orElse: () => index);
    move(next);
  }

  Future<void> report() async {
    final doc = pw.Document();
    final a = assessment!, p = person!;
    doc.addPage(
      pw.MultiPage(
        maxPages: 500,
        build: (_) => [
          pw.Header(level: 0, text: 'Atividades de Vida Diária'),
          pw.Text("${p['nome']}  |  Nascimento: ${display(p['nascimento'])}"),
          pw.Text("Período: ${display(a['inicio'])} a ${display(a['fim'])}"),
          for (int i = 0; i < questions.length; i++) ...[
            if (i == 0 ||
                questions[i]['activity'] != questions[i - 1]['activity'])
              pw.Header(level: 1, text: questions[i]['activity']),
            pw.Text(
              "${questions[i]['categoria']} - ${questions[i]['descricao']}: ${a['answers']['$i']?['value'] ?? 'Sem resposta'}",
            ),
            for (final key in ['nota', 'auxilio'])
              if ((a['answers']['$i']?[key] ?? '') != '')
                pw.Paragraph(text: a['answers']['$i'][key]),
          ],
        ],
      ),
    );
    try {
      final file = File(
        '${(await getTemporaryDirectory()).path}/avaliacao-${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(await doc.save());
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Falha ao compartilhar: $e')));
      }
    }
  }

  Widget panel(Widget child) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(
        color: Theme.of(context).colorScheme.outline,
        width: MediaQuery.highContrastOf(context) ? 2 : 1,
      ),
    ),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
  Widget heading(String text) =>
      Text(text, style: Theme.of(context).textTheme.headlineMedium);
  List<Widget> content() {
    if (error != null) {
      return [
        Text(error!),
        OutlinedButton(
          onPressed: () {
            setState(() => error = null);
            if (loaded) {
              save();
            } else {
              load();
            }
          },
          child: const Text('Tentar novamente'),
        ),
      ];
    }
    if (!loaded) return [const Center(child: CircularProgressIndicator())];
    if (person == null) {
      return [
        heading('Selecione um perfil'),
        if (profiles.isEmpty) const Text('Nenhum perfil cadastrado.'),
        for (final p in profiles)
          panel(
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(p['nome']),
              subtitle: Text(display(p['nascimento'])),
              onTap: () => setState(() {
                person = p;
                appearance.value = Map<String, dynamic>.from(
                  p["aparencia"] ?? {},
                );
              }),
            ),
          ),
        FilledButton.icon(
          onPressed: addPerson,
          icon: const Icon(Icons.person_add_alt),
          label: const Text('Cadastrar pessoa'),
        ),
      ];
    }
    if (assessment == null) {
      return [
        heading(trash ? 'Lixeira · ${person!['nome']}' : person!['nome']),
        if (!person!['avaliacoes'].any((a) => a['trash'] == trash))
          Text(
            trash ? 'A lixeira está vazia.' : 'Nenhuma avaliação registrada.',
          ),
        if (!trash)
          FilledButton.icon(
            onPressed: start,
            icon: const Icon(Icons.add),
            label: const Text('Nova avaliação de vida diária'),
          ),
        for (final a in person!['avaliacoes'])
          if (a['trash'] == trash)
            panel(
              ListTile(
                title: const Text('Atividades de vida diária'),
                subtitle: Text(
                  "${display(a['inicio'])} · ${a['fim'] == null ? 'Em andamento' : 'Concluída em ${display(a['fim'])}'}\n${a['answers'].length} de ${questions.length} respostas",
                ),
                onTap: trash
                    ? null
                    : () => setState(() {
                        assessment = a;
                        index = a['cursor'];
                      }),
                trailing: IconButton(
                  tooltip: trash ? 'Restaurar' : 'Mover para lixeira',
                  icon: Icon(trash ? Icons.restore : Icons.delete_outline),
                  onPressed: () {
                    a['trash'] = !trash;
                    save();
                  },
                ),
              ),
            ),
        if (!trash)
          TextButton(
            onPressed: () => setState(() => trash = true),
            child: const Text('Abrir lixeira'),
          ),
      ];
    }
    final q = questions[index], a = assessment!, done = a['fim'] != null;
    final fraction = answers.length / questions.length;
    final answer = answers['$index'];
    return [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          CircleAvatar(
            backgroundColor: Theme.of(
              context,
            ).extension<DetailColors>()!.activity,
            child: Icon(
              Icons.checklist_rounded,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          heading(q['activity']),
        ],
      ),
      Text('${person!['nome']} · ${(fraction * 100).round()}% respondido'),
      LinearProgressIndicator(
        value: fraction,
        semanticsLabel: "Conclusão da avaliação",
        semanticsValue: "${(fraction * 100).round()}%",
      ),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${index + 1} de ${questions.length}   ·   ${q['categoria']}'),
            const SizedBox(height: 24),
            Text(
              q['descricao'],
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 24),
            Text(answer?['value'] ?? 'A responder'),
            for (final key in ['nota', 'auxilio'])
              if ((answer?[key] ?? '') != '') Text(answer[key]),
            for (final path in answer?['fotos'] ?? [])
              Image.file(
                File(path),
                height: 120,
                errorBuilder: (_, e, s) => const Text('Foto indisponível'),
              ),
          ],
        ),
      ),
      if (!done)
        Wrap(
          alignment: WrapAlignment.spaceEvenly,
          runSpacing: 12,
          spacing: 8,
          children: [
            for (final (i, v) in ['Não', 'Parcialmente', 'Sim'].indexed)
              Semantics(
                selected: answer?['value'] == v,
                child: TextButton(
                  onPressed: () => respond(v),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Theme.of(context).colorScheme.surface,
                          border: Border.all(
                            color: Theme.of(
                              context,
                            ).extension<DetailColors>()!.icons[i],
                            width: answer?['value'] == v ? 3 : 1,
                          ),
                        ),
                        child: Icon(
                          [
                            Icons.close_rounded,
                            Icons.star_half_rounded,
                            Icons.favorite_rounded,
                          ][i],
                          size: 30,
                          color: Theme.of(
                            context,
                          ).extension<DetailColors>()!.icons[i],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(v),
                    ],
                  ),
                ),
              ),
          ],
        ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: index > 0 ? () => move(index - 1) : null,
            icon: const Icon(Icons.undo_rounded),
            label: const Text('Anterior'),
          ),
          TextButton.icon(
            onPressed: index + 1 < questions.length
                ? () => move(index + 1)
                : null,
            icon: const Icon(Icons.skip_next_rounded),
            label: Text(done ? 'Próxima' : 'Pular'),
          ),
        ],
      ),
      if (done)
        FilledButton.icon(
          onPressed: report,
          icon: const Icon(Icons.ios_share),
          label: const Text('Compartilhar PDF'),
        ),
      OutlinedButton(
        onPressed: () async {
          if (!done) {
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Concluir avaliação?'),
                content: Text(
                  '${answers.length} de ${questions.length} perguntas respondidas.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Continuar respondendo'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Concluir'),
                  ),
                ],
              ),
            );
            if (ok != true) return;
          }
          a['fim'] = done ? null : today();
          save();
        },
        child: Text(done ? 'Reabrir avaliação' : 'Concluir avaliação'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => !loaded && error == null
      ? Scaffold(
          backgroundColor: const Color(0xfff8f9f6),
          body: Center(
            child: Image.asset(
              'assets/meu_templo.png',
              width: 220,
              semanticLabel: 'Meu Templo',
            ),
          ),
        )
      : PopScope(
          canPop: person == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) back();
          },
          child: Scaffold(
            appBar: AppBar(
              leading: person == null ? null : BackButton(onPressed: back),
              title: const Text('Meu Templo'),
              actions: [
                if (person != null)
                  IconButton(
                    tooltip: 'Configurações · Aparência e acessibilidade',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AppearancePage((v) {
                          person!['aparencia'] = v;
                          appearance.value = v;
                          save();
                        }),
                      ),
                    ),
                  ),
              ],
            ),
            body: Container(
              child: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final w in content())
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: w,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
}

class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key});
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  String name = '';
  DateTime? birth;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Novo perfil')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          decoration: const InputDecoration(labelText: 'Nome'),
          onChanged: (s) => setState(() => name = s.trim()),
        ),
        ListTile(
          title: Text(
            birth == null
                ? 'Data de nascimento'
                : display(birth!.toIso8601String().substring(0, 10)),
          ),
          trailing: const Icon(Icons.calendar_month),
          onTap: () async {
            final date = await showDatePicker(
              context: context,
              firstDate: DateTime(1900),
              lastDate: DateTime.now(),
              initialDate: birth ?? DateTime.now(),
            );
            if (date != null) setState(() => birth = date);
          },
        ),
        FilledButton(
          onPressed: name.isEmpty || birth == null
              ? null
              : () => Navigator.pop(context, {
                  'nome': name,
                  'nascimento': birth!.toIso8601String().substring(0, 10),
                  'avaliacoes': [],
                }),
          child: const Text('Cadastrar'),
        ),
      ],
    ),
  );
}

class Detail extends StatefulWidget {
  final String value;
  final Data? previous;
  final String? question, profile;
  const Detail(
    this.value,
    this.previous, {
    super.key,
    this.question,
    this.profile,
  });
  @override
  State<Detail> createState() => _DetailState();
}

class _DetailState extends State<Detail> {
  late final note = TextEditingController(text: widget.previous?['nota']);
  late final aid = TextEditingController(text: widget.previous?['auxilio']);
  late final photos = List<String>.from(widget.previous?['fotos'] ?? []);
  final speech = SpeechToText();
  @override
  void dispose() {
    speech.stop();
    note.dispose();
    aid.dispose();
    super.dispose();
  }

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> dictate(TextEditingController target) async {
    try {
      if (speech.isListening) {
        await speech.stop();
        return;
      }
      if (!await speech.initialize(
        onError: (_) => message('Ditado indisponível. Digite sua resposta.'),
      )) {
        message('Reconhecimento de voz indisponível.');
        return;
      }
      final prefix = target.text.trim();
      await speech.listen(
        listenOptions: SpeechListenOptions(localeId: 'pt_BR'),
        onResult: (r) {
          if (mounted) {
            setState(
              () => target.text = [
                prefix,
                r.recognizedWords,
              ].where((s) => s.isNotEmpty).join(' '),
            );
          }
        },
      );
    } catch (e) {
      message('Falha no ditado: $e');
    }
  }

  Future<void> photo(ImageSource source) async {
    try {
      final pic = await ImagePicker().pickImage(
        source: source,
        imageQuality: 82,
      );
      if (pic == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final path =
          '${dir.path}/foto-${DateTime.now().microsecondsSinceEpoch}.${pic.name.split('.').last}';
      await pic.saveTo(path);
      if (mounted) setState(() => photos.add(path));
    } catch (e) {
      message('Falha ao anexar foto: $e');
    }
  }

  Widget field(String label, String hint, TextEditingController controller) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            minLines: 2,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: hint,
              filled: true,
              fillColor: theme.colorScheme.surface,
              suffixIcon: IconButton(
                tooltip: 'Ditar resposta para $label',
                onPressed: () => dictate(controller),
                icon: const Icon(Icons.mic_none_rounded),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final partial = widget.value == 'Parcialmente';
    final theme = Theme.of(context);
    final missing = [
      if (note.text.trim().isEmpty) 'a descrição',
      if (partial && aid.text.trim().isEmpty) 'o auxílio utilizado',
    ];
    return Scaffold(
      appBar: AppBar(title: Text(widget.value)),
      body: SafeArea(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.question != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.profile != null)
                      Text(
                        widget.profile!,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      widget.question!,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
            field(
              partial ? 'Como realiza a atividade?' : 'Qual é a dificuldade?',
              partial
                  ? 'Descreva o que a pessoa faz.'
                  : 'Descreva a dificuldade observada.',
              note,
            ),
            if (partial) ...[
              const SizedBox(height: 24),
              field(
                'Qual auxílio foi utilizado?',
                'Descreva a adaptação ou estratégia.',
                aid,
              ),
            ],
            const SizedBox(height: 24),
            Text('Fotos (opcional)', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => photo(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Câmera'),
                ),
                OutlinedButton.icon(
                  onPressed: () => photo(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galeria'),
                ),
              ],
            ),
            for (final path in photos)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Image.file(
                  File(path),
                  height: 120,
                  semanticLabel: 'Foto anexada',
                  errorBuilder: (_, e, s) => const Text('Foto indisponível'),
                ),
              ),
            const SizedBox(height: 24),
            if (missing.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Para salvar, informe ${missing.join(' e ')}.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            FilledButton.icon(
              onPressed: missing.isNotEmpty
                  ? null
                  : () => Navigator.pop(context, {
                      'nota': note.text.trim(),
                      'auxilio': aid.text.trim(),
                      'fotos': photos,
                    }),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Salvar resposta'),
            ),
          ],
        ),
      ),
    );
  }
}
