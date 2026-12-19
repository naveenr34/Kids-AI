import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../ai/answer_memory.dart';
import '../ai/brain.dart';
import '../ai/knowledge.dart';
import '../settings.dart';
import '../voice.dart';
import '../wake.dart';
import 'parent.dart';
import 'sparrow.dart';

class Line {
  Line(this.fromChild, this.text, {this.worry = false, this.remembered = false, this.known = false});
  final bool known;
  final bool fromChild;
  final String text;
  final bool worry;
  final bool remembered;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.settings, this.memory, this.wake = true, this.client, this.knowledge});
  final KnowledgePack? knowledge;
  final AppSettings settings;
  final http.Client? client;
  final AnswerStore? memory;
  final bool wake;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final brain = Brain(widget.settings, widget.memory, widget.client, widget.knowledge);
  final voice = Voice();
  final wakeWord = WakeWord();
  final lines = <Line>[];
  final typed = TextEditingController();
  final scroll = ScrollController();
  bool listening = false, thinking = false;
  String status = '';

  bool get kn => widget.settings.lang == Lang.kn;

  @override
  void initState() {
    super.initState();
    if (widget.wake) {
      voice.init();
      _startWake();
    }
    status = kn ? 'ಹಳದಿ ಬಟನ್ ಒತ್ತಿ ಏನಾದರೂ ಕೇಳು!' : 'Tap the yellow button and ask me anything!';
  }

  Future<void> _sayAgain(String text) async {
    if (!await voice.speak(text, widget.settings) && mounted) {
      setState(
        () => status = 'Gubbi cannot speak Kannada on this tablet yet. A grown-up can add a Gemini key in settings.',
      );
    }
  }

  /// Start a fresh conversation: Gubbi forgets the current topic.
  void _newChat() {
    voice.stopSpeaking();
    brain.history.clear();
    setState(() {
      lines.clear();
      status = kn ? 'ಹೊಸ ಮಾತು. ಏನಾದರೂ ಕೇಳು.' : 'New chat. Ask me anything.';
    });
  }

  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.isEmpty || thinking) return;
    voice.stopSpeaking();
    setState(() {
      lines.add(Line(true, q));
      thinking = true;
      status = kn ? 'ಗುಬ್ಬಿ ಯೋಚಿಸುತ್ತಿದೆ...' : 'Gubbi is thinking...';
    });
    _down();
    try {
      final r = await brain.ask(q);
      setState(() {
        lines.add(Line(false, r.text, worry: r.worry, remembered: r.fromMemory, known: r.fromPack));
        status = r.worry ? 'Please talk to a grown-up.' : '';
        thinking = false; // she can ask the next question while Gubbi talks
      });
      _down();
      if (!await voice.speak(r.text, widget.settings) && mounted) {
        setState(
          () => status = 'Gubbi cannot speak Kannada on this tablet yet. A grown-up can add a Gemini key in settings.',
        );
      }
    } on NoKeys {
      _openParent('Add at least one AI key so Gubbi can answer.');
    } on AllProvidersExhausted {
      setState(() => status = kn ? 'ಗುಬ್ಬಿ ಸ್ವಲ್ಪ ಮಲಗಿದೆ.' : 'Gubbi needs a little nap.');
      _nap();
    } catch (e) {
      setState(() => status = 'Hmm, something went wrong. Try again?');
    } finally {
      if (mounted) setState(() => thinking = false);
    }
  }

  Future<void> _startWake() async {
    final s = widget.settings;
    if (!s.wakeEnabled || s.picovoiceKey == null) {
      await wakeWord.stop();
      return;
    }
    final err = await wakeWord.start(s.picovoiceKey!, _onWake);
    if (mounted && err == null) {
      setState(
        () => status = kn ? '"ಗುಬ್ಬಿ" ಎಂದು ಕರೆ!' : 'Say "${wakeWord.usingGubbi ? 'Gubbi' : 'Bumblebee'}" to call me!',
      );
    }
  }

  /// "Gubbi!" was heard: listen hands-free, answer, then wait for the next call.
  Future<void> _onWake() async {
    if (thinking || listening) return;
    await wakeWord.pause();
    setState(() {
      listening = true;
      status = kn ? 'ಹೇಳು, ಕೇಳುತ್ತಿದ್ದೇನೆ...' : 'Yes? I am listening...';
    });
    final wav = await voice.listenUntilQuiet();
    setState(() => listening = false);
    if (wav != null) await _askVoice(wav);
    await wakeWord.resume();
  }

  @override
  void dispose() {
    wakeWord.stop();
    super.dispose();
  }

  /// Tap to talk. Gubbi stops listening by itself when the child goes quiet;
  /// tapping again finishes straight away.
  Future<void> _mic() async {
    if (listening) {
      voice.finishListening();
      return;
    }
    if (thinking) return;
    setState(() {
      listening = true;
      status = kn ? 'ಕೇಳುತ್ತಿದ್ದೇನೆ... ಹೇಳು' : 'I am listening...';
    });
    final wav = await voice.listenUntilQuiet();
    if (!mounted) return;
    setState(() => listening = false);
    if (wav == null) {
      setState(() => status = kn ? 'ನನಗೆ ಕೇಳಿಸಲಿಲ್ಲ. ಮತ್ತೆ ಹೇಳು.' : 'I could not hear that. Tap and try again.');
      return;
    }
    await _askVoice(wav);
  }

  /// A spoken question: heard and answered together, then spoken aloud.
  Future<void> _askVoice(Uint8List wav) async {
    voice.stopSpeaking();
    final kid = Line(true, '🎤 …');
    setState(() {
      lines.add(kid);
      thinking = true;
      status = kn ? 'ಗುಬ್ಬಿ ಯೋಚಿಸುತ್ತಿದೆ...' : 'Gubbi is thinking...';
    });
    _down();
    try {
      final out = await brain.askVoice(wav);
      if (!mounted) return;
      if (out == null) {
        setState(() {
          lines.remove(kid);
          status = kn ? 'ನನಗೆ ಕೇಳಿಸಲಿಲ್ಲ. ಮತ್ತೆ ಹೇಳು.' : 'I could not hear that. Tap and try again.';
        });
        return;
      }
      final r = out.reply;
      setState(() {
        final i = lines.indexOf(kid);
        if (out.heard.isEmpty) {
          lines.removeAt(i);
        } else {
          lines[i] = Line(true, out.heard);
        }
        lines.add(Line(false, r.text, worry: r.worry, remembered: r.fromMemory, known: r.fromPack));
        status = r.worry ? 'Please talk to a grown-up.' : '';
        thinking = false;
      });
      _down();
      await _sayAgain(r.text);
    } on NoKeys {
      setState(() => lines.remove(kid));
      _openParent('Add at least one AI key so Gubbi can answer.');
    } on AllProvidersExhausted {
      setState(() {
        lines.remove(kid);
        status = kn ? 'ಗುಬ್ಬಿ ಸ್ವಲ್ಪ ಮಲಗಿದೆ.' : 'Gubbi needs a little nap.';
      });
      _nap();
    } catch (e) {
      setState(() {
        lines.remove(kid);
        status = 'Hmm, something went wrong. Try again?';
      });
    } finally {
      if (mounted) setState(() => thinking = false);
    }
  }

  void _nap() => showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Gubbi needs a little nap'),
      content: const Text(
        'Today\'s free answers are used up. A grown-up can sign in to another AI helper or add a key.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Later')),
        FilledButton(
          onPressed: () {
            Navigator.pop(c);
            _openParent('A key ran out. Add or top up another AI helper below.');
          },
          child: const Text('I\'m a grown-up'),
        ),
      ],
    ),
  );

  Future<void> _openParent([String? reason]) async {
    if (!await parentGate(context) || !mounted) return;
    await wakeWord.stop(); // the settings screen never listens
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ParentScreen(settings: widget.settings, memory: widget.memory, reason: reason),
      ),
    );
    brain.exhausted.clear();
    await _startWake();
    setState(() {});
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (scroll.hasClients) {
      scroll.animateTo(
        scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF1D2A5C), moon = Color(0xFFFFD36E), rose = Color(0xFFFF8FA3), card = Color(0xFFFDF8EC);
    final chips = kn
        ? ['ಆಕಾಶ ಏಕೆ ನೀಲಿ?', 'ಗಣೇಶನ ಬಗ್ಗೆ ಹೇಳು', 'ದೀಪಾವಳಿ ಏಕೆ ಆಚರಿಸುತ್ತೇವೆ?', 'ಒಂದು ಕಥೆ ಹೇಳು']
        : ['Why is the sky blue?', 'Who is Lord Ganesha?', 'Why do we celebrate Diwali?', 'Tell me a bedtime story'];
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width > 700;
    final short = screen.height < 760;

    final talk = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Sparrow(size: wide ? 220 : (short ? 90 : 150), listening: listening),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: thinking ? null : _mic,
          child: Container(
            width: short ? 120 : 160,
            height: short ? 120 : 160,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: listening ? rose : moon,
              boxShadow: const [BoxShadow(offset: Offset(0, 8), color: Colors.black26)],
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(14),
            child: FittedBox(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, size: 56, color: Colors.brown.shade900),
                  Text(
                    listening ? (kn ? 'ಮುಗಿಯಿತು' : 'Done') : (kn ? 'ಮಾತಾಡು' : 'Talk to Gubbi'),
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.brown.shade900),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          status,
          textAlign: TextAlign.center,
          style: const TextStyle(color: card, fontSize: 18),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final c in chips)
              ActionChip(
                label: Text(c, style: const TextStyle(fontSize: 18)),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                onPressed: () => _ask(c),
              ),
            if (lines.isNotEmpty)
              ActionChip(
                avatar: const Icon(Icons.auto_awesome, size: 20),
                label: Text(kn ? 'ಹೊಸ ಮಾತು' : 'New chat', style: const TextStyle(fontSize: 18)),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                onPressed: thinking ? null : _newChat,
              ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: 420,
          child: TextField(
            controller: typed,
            style: const TextStyle(fontSize: 18),
            decoration: InputDecoration(
              filled: true,
              fillColor: card,
              hintText: kn ? 'ಅಥವಾ ಇಲ್ಲಿ ಬರೆ' : 'Or type a question',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onSubmitted: (v) {
              typed.clear();
              _ask(v);
            },
          ),
        ),
      ],
    );

    final chat = Container(
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(28)),
      padding: const EdgeInsets.all(16),
      child: lines.isEmpty
          ? Center(
              child: Text(
                kn ? 'ಗುಬ್ಬಿಯ ಉತ್ತರಗಳು ಇಲ್ಲಿ ಬರುತ್ತವೆ.' : 'Gubbi\'s answers will appear here.',
                style: const TextStyle(fontSize: 18),
              ),
            )
          : ListView(
              controller: scroll,
              children: [
                for (final l in lines)
                  Align(
                    alignment: l.fromChild ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: l.fromChild ? null : () => _sayAgain(l.text),
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.all(14),
                        constraints: const BoxConstraints(maxWidth: 520),
                        decoration: BoxDecoration(
                          color: l.worry
                              ? const Color(0xFFFFD6DD)
                              : (l.fromChild ? const Color(0xFFD9ECFF) : const Color(0xFFFFF2C7)),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(l.text, style: const TextStyle(fontSize: 20, height: 1.4)),
                            if (l.remembered || l.known)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  l.known ? 'Gubbi already knew this one' : 'Gubbi remembered this one',
                                  style: const TextStyle(fontSize: 13, color: Color(0xFF6B5A00)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: card,
        title: const Text('Gubbi', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 30)),
        actions: [
          TextButton(
            onPressed: () => _openParent(),
            child: const Text('Grown-ups', style: TextStyle(color: card)),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: wide
              ? Row(
                  children: [
                    Expanded(child: SingleChildScrollView(child: talk)),
                    const SizedBox(width: 16),
                    Expanded(child: chat),
                  ],
                )
              : Column(
                  // Phones and small tablets: the talk area scrolls if it doesn't fit,
                  // and the answers always keep at least 40% of the height.
                  children: [
                    Flexible(flex: 3, child: SingleChildScrollView(child: talk)),
                    const SizedBox(height: 12),
                    Expanded(flex: 2, child: chat),
                  ],
                ),
        ),
      ),
    );
  }
}
