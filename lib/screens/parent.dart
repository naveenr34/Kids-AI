import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../ai/speech.dart' show gubbiBuild;
import '../ai/answer_memory.dart';
import '../settings.dart';

/// A sum a young child can't do yet, shown before any grown-up screen.
Future<bool> parentGate(BuildContext context) async {
  final r = Random();
  // Two-digit sums keep out 6 to 10 year olds who know their tables.
  final a = 13 + r.nextInt(7), b = 6 + r.nextInt(4);
  final ctrl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Grown-ups only'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('What is $a times $b?'),
          TextField(controller: ctrl, keyboardType: TextInputType.number, autofocus: true),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
        FilledButton(onPressed: () => Navigator.pop(c, int.tryParse(ctrl.text) == a * b), child: const Text('Open')),
      ],
    ),
  );
  return ok ?? false;
}

class ParentScreen extends StatefulWidget {
  const ParentScreen({super.key, required this.settings, this.memory, this.reason});
  final AppSettings settings;
  final AnswerStore? memory;
  final String? reason;
  @override
  State<ParentScreen> createState() => _ParentScreenState();
}

class _ParentScreenState extends State<ParentScreen> {
  late final Map<ProviderId, TextEditingController> keys = {
    for (final p in ProviderId.values) p: TextEditingController(), // saved keys are never shown again
  };
  late final pico = TextEditingController();
  int? remembered;

  @override
  void initState() {
    super.initState();
    widget.memory?.count().then((n) => mounted ? setState(() => remembered = n) : null);
  }

  late final Map<ProviderId, TextEditingController> models = {
    for (final p in ProviderId.values) p: TextEditingController(text: widget.settings.model(p)),
  };

  static const _keyLinks = {
    ProviderId.gemini: 'aistudio.google.com/apikey (has a free tier)',
    ProviderId.openai: 'platform.openai.com/api-keys (pay as you go)',
    ProviderId.claude: 'console.anthropic.com (pay as you go)',
  };

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final order = s.order;
    return Scaffold(
      appBar: AppBar(title: const Text('Grown-ups settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.reason != null)
            Card(
              color: Colors.amber.shade100,
              child: Padding(padding: const EdgeInsets.all(16), child: Text(widget.reason!)),
            ),
          const _H('Child'),
          DropdownButtonFormField<AgeBand>(
            initialValue: s.age,
            decoration: const InputDecoration(labelText: 'Age band'),
            items: const [
              DropdownMenuItem(value: AgeBand.young, child: Text('3 to 5 years')),
              DropdownMenuItem(value: AgeBand.older, child: Text('6 to 10 years')),
            ],
            onChanged: (v) => setState(() => s.age = v!),
          ),
          DropdownButtonFormField<Lang>(
            initialValue: s.lang,
            decoration: const InputDecoration(labelText: 'Language Gubbi speaks'),
            items: const [
              DropdownMenuItem(value: Lang.auto, child: Text('Same as she speaks (English or ಕನ್ನಡ)')),
              DropdownMenuItem(value: Lang.en, child: Text('English')),
              DropdownMenuItem(value: Lang.kn, child: Text('ಕನ್ನಡ (Kannada)')),
              DropdownMenuItem(value: Lang.mix, child: Text('English and Kannada mixed')),
            ],
            onChanged: (v) => setState(() => s.lang = v!),
          ),
          const SizedBox(height: 12),
          Text(
            'Speaking speed: ${s.speechRate <= 0.35
                ? 'very slow'
                : s.speechRate <= 0.45
                ? 'slow and soothing'
                : 'normal'}',
          ),
          Slider(
            value: s.speechRate,
            min: 0.3,
            max: 0.6,
            divisions: 6,
            onChanged: (v) => setState(() => s.speechRate = v),
          ),
          const _H('AI helpers (tried top to bottom)'),
          const Text(
            'When one runs out of free answers, Gubbi moves to the next. Speech is understood by Gemini or OpenAI.',
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorderItem: (a, b) => setState(() {
              final l = [...order];
              final item = l.removeAt(a);
              l.insert(b, item);
              s.order = l;
            }),
            children: [
              for (final p in order)
                ExpansionTile(
                  key: ValueKey(p),
                  title: Text(p.label),
                  subtitle: Text(s.hasKey(p) ? 'Key added' : 'No key yet'),
                  childrenPadding: const EdgeInsets.all(12),
                  children: [
                    Text('Get a key at ${_keyLinks[p]}'),
                    TextField(
                      controller: keys[p],
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: s.hasKey(p) ? 'Replace key (leave empty to keep it)' : 'API key',
                      ),
                    ),
                    TextField(
                      controller: models[p],
                      decoration: const InputDecoration(labelText: 'Model'),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (s.hasKey(p))
                          TextButton(
                            onPressed: () async {
                              await s.setKey(p, null);
                              if (mounted) setState(() {});
                            },
                            child: const Text('Remove key'),
                          ),
                        FilledButton(
                          onPressed: () async {
                            if (keys[p]!.text.trim().isNotEmpty) await s.setKey(p, keys[p]!.text);
                            keys[p]!.clear();
                            await s.setModel(
                              p,
                              models[p]!.text.trim().isEmpty ? AppSettings.defaultModel(p) : models[p]!.text.trim(),
                            );
                            if (mounted) setState(() {});
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
          const _H('Wake word'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Listen for "Gubbi"'),
            subtitle: const Text(
              'Listening for the name happens only on this tablet. Nothing is sent until she says it.',
            ),
            value: s.wakeEnabled,
            onChanged: (v) => setState(() => s.wakeEnabled = v),
          ),
          TextField(
            controller: pico,
            obscureText: true,
            decoration: InputDecoration(
              labelText: s.picovoiceKey == null
                  ? 'Picovoice AccessKey (free at console.picovoice.ai)'
                  : 'Picovoice key added (type to replace)',
            ),
            onSubmitted: (v) => s.setPicovoiceKey(v),
            onChanged: (v) => s.setPicovoiceKey(v),
          ),
          const _H('Gubbi\'s memory'),
          Text(
            remembered == null
                ? 'Answers Gubbi remembers on this tablet.'
                : 'Gubbi remembers $remembered answers, so repeat questions don\'t use the AI.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                await widget.memory?.forgetAll();
                setState(() => remembered = 0);
              },
              child: const Text('Forget all remembered answers'),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Privacy: her voice is deleted right after it is turned into text. Gemini\'s free tier may use conversations to improve Google products; its paid tier does not.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 8),
          const Text('Gubbi build $gubbiBuild', style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _H extends StatelessWidget {
  const _H(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(t, style: Theme.of(context).textTheme.titleMedium),
  );
}
