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
          'max_tokens': 400,
          'system': system,
          'messages': [
            for (final m in history) {'role': m.fromChild ? 'user' : 'assistant', 'content': m.text},
          ],
        }),
      );
    case ProviderId.gemini:
      r = await c.post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
        headers: {'x-goog-api-key': apiKey, 'content-type': 'application/json'},
        body: jsonEncode({
          'systemInstruction': {
            'parts': [
              {'text': system},
            ],
          },
          'contents': [
            for (final m in history)
              {
                'role': m.fromChild ? 'user' : 'model',
                'parts': [
                  {'text': m.text},
                ],
              },
          ],
          'generationConfig': {'maxOutputTokens': 400},
        }),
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
    final r = await c.post(
      Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent'),
      headers: {'x-goog-api-key': apiKey, 'content-type': 'application/json'},
      body: jsonEncode({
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
      }),
    );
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
