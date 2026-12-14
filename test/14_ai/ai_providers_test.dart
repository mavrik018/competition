import 'dart:convert';
import 'dart:typed_data';

import 'package:competition_toolkit/14_ai/ai_providers.dart';
import 'package:competition_toolkit/14_ai/ai_text_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Records the last request and answers with [status] / [body].
MockClient _mock(
  List<http.Request> seen, {
  int status = 200,
  required Object body,
}) => MockClient((request) async {
  seen.add(request);
  return http.Response(
    body is String ? body : jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
});

Future<void> _noWait(Duration _) async {}

final _image = AiImage(Uint8List.fromList([1, 2, 3]), mimeType: 'image/png');

void main() {
  group('AiConfig', () {
    test('parses provider names and aliases', () {
      expect(AiConfig.parseProvider('Gemini'), AiProvider.gemini);
      expect(AiConfig.parseProvider('claude'), AiProvider.anthropic);
      expect(
        AiConfig.parseProvider('openai-compatible'),
        AiProvider.openaiCompatible,
      );
      expect(AiConfig.parseProvider('backend'), AiProvider.proxy);
      expect(AiConfig.parseProvider(''), AiProvider.fake);
      expect(AiConfig.parseProvider('nonsense'), AiProvider.fake);
    });

    test('isConfigured needs a key, or a URL for proxy/compatible', () {
      expect(const AiConfig(provider: AiProvider.gemini).isConfigured, isFalse);
      expect(
        const AiConfig(provider: AiProvider.gemini, apiKey: 'k').isConfigured,
        isTrue,
      );
      expect(const AiConfig(provider: AiProvider.proxy).isConfigured, isFalse);
      expect(
        const AiConfig(
          provider: AiProvider.proxy,
          baseUrl: 'http://x',
        ).isConfigured,
        isTrue,
      );
      expect(const AiConfig(provider: AiProvider.fake).isConfigured, isFalse);
    });

    test('defaults model and base URL per provider; overrides win', () {
      const groq = AiConfig(provider: AiProvider.groq, apiKey: 'k');
      expect(groq.resolvedBaseUrl, 'https://api.groq.com/openai/v1');
      expect(groq.resolvedModel, isNotEmpty);
      const custom = AiConfig(
        provider: AiProvider.anthropic,
        apiKey: 'k',
        model: 'my-model',
        baseUrl: 'https://proxy.local/v1',
      );
      expect(custom.resolvedModel, 'my-model');
      expect(custom.resolvedBaseUrl, 'https://proxy.local/v1');
    });

    test(
      'aiClientFromConfig throws not_configured; fromEnvironment falls back',
      () {
        expect(
          () => aiClientFromConfig(const AiConfig(provider: AiProvider.openai)),
          throwsA(
            isA<AiFailure>().having((f) => f.code, 'code', 'not_configured'),
          ),
        );
        // No --dart-define in tests → the fallback (or the demo fake).
        final fallback = FakeAiTextClient((_) => 'x');
        expect(aiClientFromEnvironment(fallback: fallback), same(fallback));
        expect(aiClientFromEnvironment(), isA<FakeAiTextClient>());
      },
    );

    test('builds the right client type', () {
      expect(
        aiClientFromConfig(
          const AiConfig(provider: AiProvider.gemini, apiKey: 'k'),
        ),
        isA<GeminiAiClient>(),
      );
      expect(
        aiClientFromConfig(
          const AiConfig(provider: AiProvider.openrouter, apiKey: 'k'),
        ),
        isA<OpenAiCompatibleAiClient>(),
      );
      expect(
        aiClientFromConfig(
          const AiConfig(provider: AiProvider.anthropic, apiKey: 'k'),
        ),
        isA<AnthropicAiClient>(),
      );
      expect(
        aiClientFromConfig(
          const AiConfig(provider: AiProvider.proxy, baseUrl: 'http://x/ai'),
        ),
        isA<ProxyAiClient>(),
      );
    });
  });

  group('GeminiAiClient', () {
    test('sends system, history, image, JSON mode and key header', () async {
      final seen = <http.Request>[];
      final client = GeminiAiClient(
        apiKey: 'secret',
        model: 'gemini-test',
        client: _mock(
          seen,
          body: {
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'thinking…', 'thought': true},
                    {'text': '{"ok": true}'},
                  ],
                },
                'finishReason': 'STOP',
              },
            ],
          },
        ),
      );
      final reply = await client.complete(
        AiRequest(
          system: 'Be brief',
          prompt: 'Describe',
          history: const [AiMessage.user('Hi'), AiMessage.assistant('Hello')],
          images: [_image],
          json: true,
          maxTokens: 10,
        ),
      );
      expect(reply, '{"ok": true}'); // thought parts are skipped
      final req = seen.single;
      expect(req.url.path, endsWith('/models/gemini-test:generateContent'));
      expect(req.headers['x-goog-api-key'], 'secret');
      expect(req.url.queryParameters, isEmpty); // key never in the URL
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final contents = body['contents'] as List;
      expect(contents.map((c) => (c as Map)['role']), [
        'user',
        'model',
        'user',
      ]);
      final lastParts = (contents.last as Map)['parts'] as List;
      expect((lastParts.first as Map)['inlineData'], {
        'mimeType': 'image/png',
        'data': 'AQID',
      });
      expect((body['systemInstruction'] as Map).toString(), contains('JSON'));
      final config = body['generationConfig'] as Map;
      expect(config['responseMimeType'], 'application/json');
      expect(config['maxOutputTokens'], 2048); // raised to the minimum
    });

    test('blocked prompts and safety stops become content_blocked', () async {
      for (final body in [
        {
          'promptFeedback': {'blockReason': 'SAFETY'},
        },
        {
          'candidates': [
            {
              'finishReason': 'SAFETY',
              'content': {'parts': []},
            },
          ],
        },
      ]) {
        final client = GeminiAiClient(
          apiKey: 'k',
          client: _mock([], body: body),
        );
        await expectLater(
          client.complete(const AiRequest(prompt: 'x')),
          throwsA(
            isA<AiFailure>().having((f) => f.code, 'code', 'content_blocked'),
          ),
        );
      }
    });

    test(
      'empty reply cut off by MAX_TOKENS is a readable bad_response',
      () async {
        final client = GeminiAiClient(
          apiKey: 'k',
          client: _mock(
            [],
            body: {
              'candidates': [
                {
                  'finishReason': 'MAX_TOKENS',
                  'content': {'parts': []},
                },
              ],
            },
          ),
        );
        await expectLater(
          client.complete(const AiRequest(prompt: 'x')),
          throwsA(
            isA<AiFailure>()
                .having((f) => f.code, 'code', 'bad_response')
                .having((f) => f.message, 'message', contains('cut off')),
          ),
        );
      },
    );
  });

  group('HTTP failure mapping', () {
    Future<AiFailure> failureFor(int status, {Object body = const {}}) async {
      final client = OpenAiCompatibleAiClient(
        apiKey: 'k',
        model: 'm',
        client: _mock([], status: status, body: body),
        wait: _noWait,
      );
      try {
        await client.complete(const AiRequest(prompt: 'x'));
      } on AiFailure catch (f) {
        return f;
      }
      fail('expected AiFailure');
    }

    test(
      'status codes map to stable codes; provider text stays out of the message',
      () async {
        final unauthorized = await failureFor(
          401,
          body: {
            'error': {'message': 'Incorrect API key sk-abc'},
          },
        );
        expect(unauthorized.code, 'unauthorized');
        expect(unauthorized.message, isNot(contains('sk-abc')));
        expect((await failureFor(404)).code, 'invalid_request');
        expect((await failureFor(400)).code, 'invalid_request');
        expect((await failureFor(429)).code, 'rate_limited');
        expect((await failureFor(503)).code, 'provider_error');
      },
    );

    test('rate limits are retried once, then succeed', () async {
      var calls = 0;
      final client = OpenAiCompatibleAiClient(
        apiKey: 'k',
        model: 'm',
        wait: _noWait,
        client: MockClient((_) async {
          calls++;
          return calls == 1
              ? http.Response('{}', 429)
              : http.Response(
                  jsonEncode({
                    'choices': [
                      {
                        'message': {'content': 'done'},
                        'finish_reason': 'stop',
                      },
                    ],
                  }),
                  200,
                );
        }),
      );
      expect(await client.complete(const AiRequest(prompt: 'x')), 'done');
      expect(calls, 2);
    });

    test(
      'non-JSON 200 body is bad_response; network error is network',
      () async {
        final html = OpenAiCompatibleAiClient(
          apiKey: 'k',
          model: 'm',
          client: MockClient(
            (_) async => http.Response('<html>proxy</html>', 200),
          ),
        );
        await expectLater(
          html.complete(const AiRequest(prompt: 'x')),
          throwsA(
            isA<AiFailure>().having((f) => f.code, 'code', 'bad_response'),
          ),
        );
        final offline = OpenAiCompatibleAiClient(
          apiKey: 'k',
          model: 'm',
          client: MockClient(
            (_) async => throw http.ClientException('no route'),
          ),
        );
        await expectLater(
          offline.complete(const AiRequest(prompt: 'x')),
          throwsA(isA<AiFailure>().having((f) => f.code, 'code', 'network')),
        );
      },
    );

    test('a hung request times out', () async {
      final client = OpenAiCompatibleAiClient(
        apiKey: 'k',
        model: 'm',
        timeout: const Duration(milliseconds: 20),
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(seconds: 1));
          return http.Response('{}', 200);
        }),
      );
      await expectLater(
        client.complete(const AiRequest(prompt: 'x')),
        throwsA(isA<AiFailure>().having((f) => f.code, 'code', 'timeout')),
      );
    });
  });

  group('OpenAiCompatibleAiClient', () {
    test('builds chat messages with a data-URL image and JSON mode', () async {
      final seen = <http.Request>[];
      final client = OpenAiCompatibleAiClient(
        apiKey: 'k',
        model: 'gpt-x',
        baseUrl: 'https://api.example.com/v1/',
        maxTokensField: 'max_completion_tokens',
        client: _mock(
          seen,
          body: {
            'choices': [
              {
                'message': {
                  'content': [
                    {'type': 'text', 'text': 'A cat'},
                  ],
                },
              },
            ],
          },
        ),
      );
      final reply = await client.complete(
        AiRequest(prompt: 'What is it?', images: [_image], json: true),
      );
      expect(reply, 'A cat');
      final req = seen.single;
      expect(req.url.toString(), 'https://api.example.com/v1/chat/completions');
      expect(req.headers['authorization'], 'Bearer k');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['max_completion_tokens'], 2048);
      expect(body['response_format'], {'type': 'json_object'});
      final messages = body['messages'] as List;
      expect((messages.first as Map)['role'], 'system');
      final parts = (messages.last as Map)['content'] as List;
      expect(
        ((parts.last as Map)['image_url'] as Map)['url'],
        'data:image/png;base64,AQID',
      );
    });

    test('refusals and content filters become content_blocked', () async {
      final client = OpenAiCompatibleAiClient(
        apiKey: '',
        model: 'm',
        client: _mock(
          [],
          body: {
            'choices': [
              {
                'message': {'content': null, 'refusal': 'No'},
                'finish_reason': 'stop',
              },
            ],
          },
        ),
      );
      await expectLater(
        client.complete(const AiRequest(prompt: 'x')),
        throwsA(
          isA<AiFailure>().having((f) => f.code, 'code', 'content_blocked'),
        ),
      );
    });
  });

  group('AnthropicAiClient', () {
    test(
      'uses x-api-key and the API version, no sampling params, text blocks only',
      () async {
        final seen = <http.Request>[];
        final client = AnthropicAiClient(
          apiKey: 'k',
          client: _mock(
            seen,
            body: {
              'content': [
                {'type': 'thinking', 'thinking': ''},
                {'type': 'text', 'text': 'Answer'},
              ],
              'stop_reason': 'end_turn',
            },
          ),
        );
        expect(
          await client.complete(
            AiRequest(system: 'S', prompt: 'P', images: [_image]),
          ),
          'Answer',
        );
        final req = seen.single;
        expect(req.url.path, '/v1/messages');
        expect(req.headers['x-api-key'], 'k');
        expect(req.headers['anthropic-version'], AnthropicAiClient.apiVersion);
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body.containsKey('temperature'), isFalse);
        expect(body['system'], 'S');
        final content =
            ((body['messages'] as List).last as Map)['content'] as List;
        expect((content.first as Map)['type'], 'image');
        expect(
          ((content.first as Map)['source'] as Map)['media_type'],
          'image/png',
        );
      },
    );

    test('refusal stop reason → content_blocked; 529 is retryable', () async {
      final refused = AnthropicAiClient(
        apiKey: 'k',
        client: _mock([], body: {'content': [], 'stop_reason': 'refusal'}),
      );
      await expectLater(
        refused.complete(const AiRequest(prompt: 'x')),
        throwsA(
          isA<AiFailure>().having((f) => f.code, 'code', 'content_blocked'),
        ),
      );
      final overloaded = AnthropicAiClient(
        apiKey: 'k',
        wait: _noWait,
        client: _mock([], status: 529, body: {}),
      );
      await expectLater(
        overloaded.complete(const AiRequest(prompt: 'x')),
        throwsA(
          isA<AiFailure>()
              .having((f) => f.code, 'code', 'provider_error')
              .having((f) => f.retryable, 'retryable', true),
        ),
      );
    });
  });

  group('ProxyAiClient', () {
    test(
      'posts AiRequest.toJson with a bearer token; reads both shapes',
      () async {
        final seen = <http.Request>[];
        final client = ProxyAiClient(
          url: 'https://api.app/ai/complete',
          authToken: () async => 'jwt',
          client: _mock(
            seen,
            body: {
              'ok': true,
              'data': {'text': 'from server'},
            },
          ),
        );
        final reply = await client.complete(
          const AiRequest(
            prompt: 'Hi',
            history: [AiMessage.user('a'), AiMessage.assistant('b')],
          ),
        );
        expect(reply, 'from server');
        expect(seen.single.headers['authorization'], 'Bearer jwt');
        final sent = jsonDecode(seen.single.body) as Map<String, dynamic>;
        expect(sent['prompt'], 'Hi');
        expect(sent['history'], [
          {'role': 'user', 'text': 'a'},
          {'role': 'assistant', 'text': 'b'},
        ]);
        expect(sent['maxTokens'], 1024); // not raised for proxies

        final plain = ProxyAiClient(
          url: 'http://x',
          client: _mock([], body: {'text': ' plain '}),
        );
        expect(await plain.complete(const AiRequest(prompt: 'x')), 'plain');
      },
    );

    test('server envelope errors keep the server code and message', () async {
      final client = ProxyAiClient(
        url: 'http://x',
        wait: _noWait,
        client: _mock(
          [],
          status: 429,
          body: {
            'ok': false,
            'error': {
              'code': 'limit_reached',
              'message': 'Daily AI limit reached.',
              'retryable': false,
            },
          },
        ),
      );
      await expectLater(
        client.complete(const AiRequest(prompt: 'x')),
        throwsA(
          isA<AiFailure>()
              .having((f) => f.code, 'code', 'limit_reached')
              .having((f) => f.message, 'message', 'Daily AI limit reached.'),
        ),
      );
    });
  });

  test('AiRequest.toJson includes images as base64 and omits empty parts', () {
    expect(const AiRequest(prompt: 'p').toJson(), {
      'prompt': 'p',
      'maxTokens': 1024,
    });
    final json = AiRequest(prompt: 'p', images: [_image], json: true).toJson();
    expect(json['images'], [
      {'mimeType': 'image/png', 'data': 'AQID'},
    ]);
    expect(json['json'], true);
  });
}
