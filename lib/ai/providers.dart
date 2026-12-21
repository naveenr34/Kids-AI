import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../settings.dart';

class ChatMsg {
  ChatMsg(this.fromChild, this.text);
  final bool fromChild;
  final String text;
}

/// Thrown when a provider's free quota or credit is used up (HTTP 429/402 or a quota error).
class QuotaExceeded implements Exception {
  QuotaExceeded(this.provider);
  final ProviderId provider;
}

class ProviderError implements Exception {
  ProviderError(this.provider, this.message);
  final ProviderId provider;
  final String message;
  @override
  String toString() => '${provider.label}: $message';
}

/// Fast Gemini models, newest first. A model the key cannot use (404), or one that is
/// overloaded or down right now (5xx, e.g. 503 "high demand"), is skipped.
const geminiFast = ['gemini-3.5-flash-lite', 'gemini-flash-lite-latest', 'gemini-flash-latest'];

Future<http.Response> _gemini(http.Client c, String apiKey, List<String> models, Map<String, dynamic> body) async {
  late http.Response r;
  for (final m in {...models}) {
    r = await c
        .post(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
          headers: {'x-goog-api-key': apiKey, 'content-type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 25));
    if (r.statusCode != 404 && r.statusCode < 500) return r;
  }
  return r;
}

List<Map<String, dynamic>> _geminiHistory(List<ChatMsg> history) => [
  for (final m in history)
    {
      'role': m.fromChild ? 'user' : 'model',
      'parts': [
        {'text': m.text},
      ],
    },
];

/// One Gemini call that both hears the child's question (audio) and answers it,
/// so a spoken question needs one trip to the internet instead of two.
Future<({String heard, String reply})> askGeminiByVoice({
  required String apiKey,
  required String model,
  required String system,
  required List<ChatMsg> history,
  required Uint8List wav,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  final r = await _gemini(
    c,
    apiKey,
    [model, ...geminiFast],
    {
      'systemInstruction': {
        'parts': [
          {
            'text':
                '$system\nThe child\'s question is in the audio. It may be English or Kannada. '
                'Return JSON: {"heard": exactly what the child said, in Kannada script if Kannada, "reply": what Gubbi says}. '
                'If you cannot make out the words, set heard to "" and kindly ask them to say it again.',
          },
        ],
      },
      'contents': [
        ..._geminiHistory(history),
        {
          'role': 'user',
          'parts': [
            {
              'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(wav)},
            },
          ],
        },
      ],
      'generationConfig': {'maxOutputTokens': 600, 'responseMimeType': 'application/json'},
    },
  );
  _check(ProviderId.gemini, r);
  final j = jsonDecode(utf8.decode(r.bodyBytes));
  final raw = ((j['candidates'] as List).first['content']['parts'] as List).map((x) => x['text'] ?? '').join();
  try {
    final out = jsonDecode(raw) as Map<String, dynamic>;
    return (heard: '${out['heard'] ?? ''}'.trim(), reply: '${out['reply'] ?? ''}'.trim());
  } catch (_) {
    return (heard: '', reply: raw.trim());
  }
}

/// Sends one conversation to one AI service and returns Gubbi's reply.
Future<String> askProvider(
  ProviderId p, {
  required String apiKey,
  required String model,
  required String system,
  required List<ChatMsg> history,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  late http.Response r;
  switch (p) {
    case ProviderId.claude:
      r = await c.post(
        Uri.parse('https://api.anthropic.com/v1/messages'),
        headers: {'x-api-key': apiKey, 'anthropic-version': '2023-06-01', 'content-type': 'application/json'},
        body: jsonEncode({
          'model': model,
          'max_tokens': 600,
          'system': system,
          'messages': [
            for (final m in history) {'role': m.fromChild ? 'user' : 'assistant', 'content': m.text},
          ],
        }),
      );
    case ProviderId.gemini:
      r = await _gemini(
        c,
        apiKey,
        [model, ...geminiFast],
        {
          'systemInstruction': {
            'parts': [
              {'text': system},
            ],
          },
          'contents': _geminiHistory(history),
          'generationConfig': {'maxOutputTokens': 600},
        },
      );
    case ProviderId.openai:
      r = await c.post(
        Uri.parse('https://api.openai.com/v1/chat/completions'),
        headers: {'authorization': 'Bearer $apiKey', 'content-type': 'application/json'},
        body: jsonEncode({
          'model': model,
          'messages': [
            {'role': 'system', 'content': system},
            for (final m in history) {'role': m.fromChild ? 'user' : 'assistant', 'content': m.text},
          ],
        }),
      );
  }
  _check(p, r);
  final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  final text = switch (p) {
    ProviderId.claude => (j['content'] as List).where((b) => b['type'] == 'text').map((b) => b['text']).join(),
    ProviderId.gemini =>
      ((j['candidates'] as List).first['content']['parts'] as List).map((x) => x['text'] ?? '').join(),
    ProviderId.openai => (j['choices'] as List).first['message']['content'] as String,
  };
  return text.trim();
}

/// Turns the child's recorded speech (WAV) into text, using Gemini or OpenAI.
/// Claude does not accept audio, so it is not used here.
Future<String> transcribe(ProviderId p, {required String apiKey, required Uint8List wav, http.Client? client}) async {
  final c = client ?? http.Client();
  if (p == ProviderId.gemini) {
    final r = await _gemini(c, apiKey, geminiFast, {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {
              'text': 'Write down exactly what this young child says. It may be English or Kannada (use Kannada script). Reply with only the words.',
            },
            {
              'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(wav)},
            },
          ],
        },
      ],
    });
    _check(p, r);
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    return ((j['candidates'] as List).first['content']['parts'] as List).map((x) => x['text'] ?? '').join().trim();
  }
  if (p == ProviderId.openai) {
    final req = http.MultipartRequest('POST', Uri.parse('https://api.openai.com/v1/audio/transcriptions'))
      ..headers['authorization'] = 'Bearer $apiKey'
      ..fields['model'] = 'gpt-4o-mini-transcribe'
      ..files.add(http.MultipartFile.fromBytes('file', wav, filename: 'speech.wav'));
    final r = await http.Response.fromStream(await c.send(req));
    _check(p, r);
    return (jsonDecode(utf8.decode(r.bodyBytes))['text'] as String).trim();
  }
  throw ProviderError(p, 'cannot transcribe audio');
}

void _check(ProviderId p, http.Response r) {
  if (r.statusCode == 429 || r.statusCode == 402) throw QuotaExceeded(p);
  if (r.statusCode >= 400) {
    final body = utf8.decode(r.bodyBytes);
    if (RegExp(r'quota|insufficient|credit balance|RESOURCE_EXHAUSTED', caseSensitive: false).hasMatch(body)) {
      throw QuotaExceeded(p);
    }
    throw ProviderError(p, 'HTTP ${r.statusCode}');
  }
}
