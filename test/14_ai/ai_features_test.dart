import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:competition_toolkit/14_ai/ai_assistant.dart';
import 'package:competition_toolkit/14_ai/ai_chat.dart';
import 'package:competition_toolkit/14_ai/ai_embeddings.dart';
import 'package:competition_toolkit/14_ai/ai_json.dart';
import 'package:competition_toolkit/14_ai/ai_speech.dart';
import 'package:competition_toolkit/14_ai/ai_text_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers.dart';

final _image = AiImage(Uint8List.fromList([1, 2, 3]));

ProviderContainer _container(AiTextClient client) {
  final container = ProviderContainer(
    overrides: [aiTextClientProvider.overrideWithValue(client)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('extractJson', () {
    test('plain, fenced and prose-wrapped JSON', () {
      expect(extractJson('{"a": 1}'), {'a': 1});
      expect(extractJson('```json\n[1, 2]\n```'), [1, 2]);
      expect(
        extractJson('Here you go: {"title": "Plan {draft}", "n": [1]} Enjoy!'),
        {
          'title': 'Plan {draft}',
          'n': [1],
        },
      );
    });

    test('no JSON throws FormatException', () {
      expect(() => extractJson('nothing here'), throwsFormatException);
      expect(() => extractJson('{"broken": '), throwsFormatException);
    });
  });

  group('generateJsonObject / generateJsonList', () {
    test(
      'asks in JSON mode and validates required keys with one repair',
      () async {
        var call = 0;
        final fake = FakeAiTextClient(
          (_) => ++call == 1 ? '{"title": "x"}' : '{"title": "x", "days": []}',
        );
        final json = await generateJsonObject(
          fake,
          const AiRequest(prompt: 'plan'),
          requiredKeys: {'title', 'days'},
        );
        expect(json['days'], isEmpty);
        expect(fake.requests.first.json, isTrue);
        expect(fake.requests.last.prompt, contains('Missing keys: days'));
      },
    );

    test(
      'custom validation failure after repairs → AiFailure bad_response',
      () async {
        final fake = FakeAiTextClient((_) => '{"score": 50}');
        await expectLater(
          generateJsonObject(
            fake,
            const AiRequest(prompt: 'rate'),
            validate: (j) =>
                (readNum(j, 'score') ?? 0) <= 10 ? null : 'score must be 0-10',
          ),
          throwsA(
            isA<AiFailure>().having((f) => f.code, 'code', 'bad_response'),
          ),
        );
        expect(fake.requests, hasLength(2));
      },
    );

    test('transport failures are not retried', () async {
      final fake = FakeAiTextClient.failing();
      await expectLater(
        generateJsonObject(fake, const AiRequest(prompt: 'x')),
        throwsA(
          isA<AiFailure>().having((f) => f.code, 'code', 'provider_error'),
        ),
      );
      expect(fake.requests, hasLength(1));
    });

    test(
      'lists: bare array or single array inside an object; empty rejected',
      () async {
        expect(
          await generateJsonList(
            FakeAiTextClient((_) => '["a","b"]'),
            const AiRequest(prompt: 'x'),
          ),
          ['a', 'b'],
        );
        expect(
          await generateJsonList(
            FakeAiTextClient((_) => '{"items": ["c"]}'),
            const AiRequest(prompt: 'x'),
          ),
          ['c'],
        );
        await expectLater(
          generateJsonList(
            FakeAiTextClient((_) => '[]'),
            const AiRequest(prompt: 'x'),
          ),
          throwsA(isA<AiFailure>()),
        );
      },
    );
  });

  test('null-safe readers tolerate model quirks', () {
    final json = <String, Object?>{
      'name': '  Ali ',
      'blank': '   ',
      'amount': '\$1,250.50',
      'qty': 3,
      'paid': 'yes',
      'tags': ['a', '', null, 'b'],
      'date': '2026-03-04',
      'category': 'FOOD',
      'nested': {'x': 1},
    };
    expect(readString(json, 'name'), 'Ali');
    expect(readString(json, 'blank'), isNull);
    expect(readString(json, 'nested'), isNull);
    expect(readNum(json, 'amount'), 1250.5);
    expect(readNum(json, 'qty'), 3);
    expect(readNum(json, 'missing'), isNull);
    expect(readBool(json, 'paid'), isTrue);
    expect(readStringList(json, 'tags'), ['a', 'b']);
    expect(readDate(json, 'date'), DateTime(2026, 3, 4));
    expect(readEnum(json, 'category', ['food', 'travel']), 'food');
    expect(readEnum(json, 'name', ['food']), isNull);
    expect(readList(json, 'name'), isEmpty);
  });

  group('AiAssistant new features', () {
    test('translate keeps numbers or falls back to the original', () async {
      final ok = await AiAssistant(
        FakeAiTextClient((_) => 'Tienes 3 tareas.'),
      ).translate('You have 3 tasks.', targetLanguage: 'Spanish');
      expect((ok.value, ok.source), ('Tienes 3 tareas.', AiSource.ai));
      final changed = await AiAssistant(
        FakeAiTextClient((_) => 'Tienes tareas.'),
      ).translate('You have 3 tasks.', targetLanguage: 'Spanish');
      expect(
        (changed.value, changed.usedFallback),
        ('You have 3 tasks.', true),
      );
    });

    test(
      'answer is grounded: context goes in markers; fallback quotes the context',
      () async {
        const context =
            'The clinic opens at 9 AM. Parking is free on weekends.';
        final fake = FakeAiTextClient((_) => 'It opens at 9 AM.');
        final ai = await AiAssistant(
          fake,
        ).answer('When does the clinic open?', context: context);
        expect(ai.value, 'It opens at 9 AM.');
        expect(fake.requests.single.prompt, contains('<<<'));
        expect(fake.requests.single.system, contains('only the context'));

        final offline = await AiAssistant(
          FakeAiTextClient.failing(),
        ).answer('Is parking free?', context: context);
        expect(offline.usedFallback, isTrue);
        expect(offline.value, 'Parking is free on weekends.');
        final unknown = await AiAssistant(
          FakeAiTextClient.failing(),
        ).answer('Do you sell pizza?', context: context);
        expect(unknown.value, contains("don't know"));
      },
    );

    test(
      'image features attach the image; extraction validates JSON',
      () async {
        final fake = FakeAiTextClient(
          (req) => req.json
              ? '{"total": "12.50", "merchant": "Cafe", "extra": 1}'
              : 'A receipt.',
        );
        final ai = AiAssistant(fake);
        final description = await ai.describeImage(_image);
        expect(description.value, 'A receipt.');
        expect(fake.requests.last.images, hasLength(1));
        final fields = await ai.extractFieldsFromImage(
          _image,
          fields: {
            'total': 'number',
            'merchant': 'shop name',
            'date': 'ISO date',
          },
        );
        expect(fields.value, {
          'total': '12.50',
          'merchant': 'Cafe',
          'date': null,
        });
        final failed = await AiAssistant(
          FakeAiTextClient.failing(),
        ).extractFieldsFromImage(_image, fields: {'total': 'number'});
        expect(failed.value, isEmpty);
        expect(failed.usedFallback, isTrue);
      },
    );

    test(
      'suggest returns at most count strings or the rule-based fallback',
      () async {
        final ok = await AiAssistant(
          FakeAiTextClient(
            (_) => '{"items": ["Walk", "", "Read", "Cook", "Nap"]}',
          ),
        ).suggest('weekend ideas', count: 3);
        expect(ok.value, ['Walk', 'Read', 'Cook']);
        final fallback = await AiAssistant(
          FakeAiTextClient.failing(),
        ).suggest('x', fallback: ['Rule idea']);
        expect(fallback.value, ['Rule idea']);
      },
    );

    test('bestMatchingSentence', () {
      expect(
        bestMatchingSentence('price of tickets', 'Tickets cost 5. Doors at 7.'),
        'Tickets cost 5.',
      );
      expect(bestMatchingSentence('zebra', 'Tickets cost 5.'), isNull);
    });
  });

  group('ChatController', () {
    NotifierProvider<ChatController, ChatState> provider(ChatConfig config) =>
        NotifierProvider<ChatController, ChatState>(
          () => ChatController(config),
        );

    test(
      'greeting is shown but never sent; replies are labelled as model output',
      () async {
        final fake = FakeAiTextClient((req) => 'Reply to ${req.prompt}');
        final container = _container(fake);
        final chat = provider(const ChatConfig(greeting: 'Hi!'));
        await container.read(chat.notifier).send('  hello  ');
        final state = container.read(chat);
        expect(state.messages.map((m) => m.text), [
          'Hi!',
          'hello',
          'Reply to hello',
        ]);
        expect(state.messages.last.fromModel, isTrue);
        expect(state.messages.first.fromModel, isFalse);
        expect(fake.requests.single.history, isEmpty);
      },
    );

    test('blank input and double sends are ignored', () async {
      final gate = Completer<String>();
      final fake = FakeAiTextClient((_) => gate.future);
      final container = _container(fake);
      final chat = provider(const ChatConfig());
      final notifier = container.read(chat.notifier);
      await notifier.send('   ');
      final first = notifier.send('one');
      await notifier.send('two'); // while sending
      expect(container.read(chat).isSending, isTrue);
      gate.complete('ok');
      await first;
      expect(container.read(chat).messages.map((m) => m.text), ['one', 'ok']);
      expect(fake.requests, hasLength(1));
    });

    test(
      'history alternates, is trimmed, and context is injected as data',
      () async {
        final fake = FakeAiTextClient((req) => 'r${req.prompt}');
        final container = _container(fake);
        final chat = provider(
          ChatConfig(
            historyLimit: 2,
            contextBuilder: (_) => 'Order #7 ships Monday',
          ),
        );
        final notifier = container.read(chat.notifier);
        await notifier.send('a');
        await notifier.send('b');
        await notifier.send('c');
        final last = fake.requests.last;
        expect(last.history.map((m) => m.text), ['b', 'rb']);
        expect(last.history.first.role, AiRole.user);
        expect(last.system, contains('<<<\nOrder #7 ships Monday\n>>>'));
      },
    );

    test(
      'failure marks the message, shows an error and retry succeeds',
      () async {
        var fail = true;
        final container = _container(
          FakeAiTextClient(
            (_) =>
                fail ? throw const AiFailure('network', 'Offline.') : 'Back!',
          ),
        );
        final chat = provider(const ChatConfig());
        await container.read(chat.notifier).send('hello');
        var state = container.read(chat);
        expect(state.messages.single.failed, isTrue);
        expect(state.errorMessage, 'Offline.');
        expect(state.canRetry, isTrue);
        fail = false;
        await container.read(chat.notifier).retry();
        state = container.read(chat);
        expect(state.messages.map((m) => (m.text, m.failed)), [
          ('hello', false),
          ('Back!', false),
        ]);
        expect(state.error, isNull);
      },
    );

    test(
      'fallbackReply answers when the model fails; too-long input is refused',
      () async {
        final container = _container(FakeAiTextClient.failing());
        final chat = provider(
          ChatConfig(maxInputLength: 10, fallbackReply: (text) => 'FAQ: $text'),
        );
        await container.read(chat.notifier).send('help me');
        expect(container.read(chat).messages.last.text, 'FAQ: help me');
        expect(container.read(chat).messages.last.fromModel, isFalse);
        await container.read(chat.notifier).send('x' * 11);
        expect(container.read(chat).errorMessage, contains('too long'));
      },
    );
  });

  group('AiChatView', () {
    testWidgets('send button disabled until text; suggestions send', (
      tester,
    ) async {
      final sent = <String>[];
      await tester.pumpWidget(
        wrap(
          AiChatView(
            state: const ChatState(),
            onSend: sent.add,
            suggestions: const ['What can you do?'],
          ),
        ),
      );
      final send = find.widgetWithIcon(IconButton, Icons.send_rounded);
      expect(tester.widget<IconButton>(send).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  hi ');
      await tester.pump();
      await tester.tap(send);
      expect(sent, ['hi']);
      await tester.tap(find.text('What can you do?'));
      expect(sent, ['hi', 'What can you do?']);
    });

    testWidgets('shows AI label, typing indicator, and error with retry', (
      tester,
    ) async {
      var retried = false;
      final state = ChatState(
        messages: [
          ChatMessage(
            id: '1',
            author: ChatAuthor.user,
            text: 'q',
            createdAt: DateTime(2026),
            failed: true,
          ),
          ChatMessage(
            id: '2',
            author: ChatAuthor.assistant,
            text: '**bold** answer',
            createdAt: DateTime(2026),
            fromModel: true,
          ),
        ],
        error: const AiFailure('timeout', 'Too slow.'),
      );
      await tester.pumpWidget(
        wrap(
          AiChatView(
            state: state,
            onSend: (_) {},
            onRetry: () => retried = true,
          ),
        ),
      );
      expect(find.text('✨ AI'), findsOneWidget);
      expect(find.text('Too slow.'), findsOneWidget);
      // The last message is not failed here, so no retry button.
      expect(find.text('Retry'), findsNothing);

      await tester.pumpWidget(
        wrap(
          AiChatView(
            state: ChatState(
              messages: [state.messages.first],
              error: state.error,
              isSending: false,
            ),
            onSend: (_) {},
            onRetry: () => retried = true,
          ),
        ),
      );
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);

      await tester.pumpWidget(
        wrap(
          AiChatView(state: const ChatState(isSending: true), onSend: (_) {}),
        ),
      );
      expect(find.bySemanticsLabel('Assistant is typing'), findsOneWidget);
    });
  });

  group('embeddings and semantic search', () {
    test('vectorCosine edge cases', () {
      expect(vectorCosine([1, 0], [1, 0]), closeTo(1, 1e-9));
      expect(vectorCosine([1, 0], [0, 1]), 0);
      expect(vectorCosine([0, 0], [1, 1]), 0);
      expect(vectorCosine([1], [1, 2]), 0);
    });

    test(
      'local index ranks shared vocabulary first and labels the fallback',
      () async {
        final index = await SemanticIndex.build(
          items: [
            'Monthly budget planning',
            'Football match tonight',
            'Budgeting tips for students',
          ],
          textOf: (s) => s,
          embedder: const LocalHashEmbedding(),
        );
        expect(index.usedFallback, isFalse);
        final hits = await index.search('budgeting for students');
        expect(hits.first.item, 'Budgeting tips for students');
        expect(
          hits.map((h) => h.item),
          isNot(contains('Football match tonight')),
        );
        expect(await index.search('   '), isEmpty);
      },
    );

    test('remote failure → whole index uses the fallback', () async {
      final failing = GeminiEmbeddingClient(
        apiKey: 'k',
        client: MockClient((_) async => http.Response('{}', 401)),
      );
      final index = await SemanticIndex.build(
        items: ['a b c'],
        textOf: (s) => s,
        embedder: failing,
      );
      expect(index.usedFallback, isTrue);
      expect(index.length, 1);
    });

    test('Gemini batch embeddings request and parse', () async {
      late Map<String, dynamic> sent;
      final client = GeminiEmbeddingClient(
        apiKey: 'k',
        client: MockClient((req) async {
          sent = jsonDecode(req.body) as Map<String, dynamic>;
          expect(req.url.path, endsWith(':batchEmbedContents'));
          return http.Response(
            jsonEncode({
              'embeddings': [
                {
                  'values': [0.1, 0.2],
                },
                {
                  'values': [0.3, 0.4],
                },
              ],
            }),
            200,
          );
        }),
      );
      final vectors = await client.embed(['x', 'y']);
      expect(vectors, [
        [0.1, 0.2],
        [0.3, 0.4],
      ]);
      expect((sent['requests'] as List).length, 2);
    });

    test('OpenAI embeddings are re-ordered by index', () async {
      final client = OpenAiEmbeddingClient(
        apiKey: 'k',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'data': [
                {
                  'index': 1,
                  'embedding': [2.0],
                },
                {
                  'index': 0,
                  'embedding': [1.0],
                },
              ],
            }),
            200,
          ),
        ),
      );
      expect(await client.embed(['a', 'b']), [
        [1.0],
        [2.0],
      ]);
    });
  });

  group('text to speech', () {
    test('fake records speech and stop completes it early', () async {
      final tts = FakeTextToSpeech(duration: const Duration(seconds: 5));
      final speaking = tts.speak('Hello');
      await tts.stop();
      await speaking;
      await tts.speak('   ');
      expect(tts.spoken, ['Hello']);
    });

    testWidgets('SpeakButton toggles between read and stop', (tester) async {
      final tts = FakeTextToSpeech(duration: const Duration(milliseconds: 100));
      await tester.pumpWidget(wrap(SpeakButton(text: 'Hi', tts: tts)));
      await tester.tap(find.byTooltip('Read aloud'));
      await tester.pump();
      expect(find.byTooltip('Stop reading'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byTooltip('Read aloud'), findsOneWidget);
      expect(tts.spoken, ['Hi']);
    });
  });
}
