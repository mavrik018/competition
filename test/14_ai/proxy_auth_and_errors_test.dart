// Regression tests: the proxy AI client follows the user's session (token
// read per request, 401 handled), and AI / Edge Function / location
// failures keep their user-safe wording through AppException.from.

import 'dart:convert';

import 'package:competition_toolkit/10_backend/app_exception.dart';
import 'package:competition_toolkit/10_backend/edge_function_client.dart';
import 'package:competition_toolkit/12_common_features/location_service.dart';
import 'package:competition_toolkit/14_ai/ai_providers.dart';
import 'package:competition_toolkit/14_ai/ai_text_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('proxy authentication', () {
    test('aiClientFromConfig reads the token before every request, so '
        'refreshed tokens and sign-out are followed', () async {
      final sent = <String?>[];
      var token = 'token-1';
      String? current() => token.isEmpty ? null : token;
      final client = aiClientFromConfig(
        const AiConfig(
          provider: AiProvider.proxy,
          baseUrl: 'https://api.test/ai/complete',
        ),
        authToken: () async => current(),
        client: MockClient((req) async {
          sent.add(req.headers['Authorization']);
          return http.Response(
            jsonEncode({
              'ok': true,
              'data': {'text': 'hi'},
            }),
            200,
          );
        }),
      );
      await client.complete(const AiRequest(prompt: 'a'));
      token = 'token-2'; // refreshed
      await client.complete(const AiRequest(prompt: 'b'));
      token = ''; // signed out
      await client.complete(const AiRequest(prompt: 'c'));
      expect(sent, ['Bearer token-1', 'Bearer token-2', null]);
    });

    test('a 401 from the proxy calls onUnauthorized and asks to sign in',
        () async {
      var signedOut = 0;
      final client = aiClientFromConfig(
        const AiConfig(provider: AiProvider.proxy, baseUrl: 'https://p'),
        authToken: () async => 'expired',
        onUnauthorized: () => signedOut++,
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'ok': false,
              'error': {'code': 'unauthorized', 'message': 'Please sign in.'},
            }),
            401,
          ),
        ),
      );
      final failure = await client
          .complete(const AiRequest(prompt: 'x'))
          .then<AiFailure?>((_) => null, onError: (Object e) => e as AiFailure);
      expect(signedOut, 1);
      expect(failure!.code, 'unauthorized');
      final mapped = AppException.from(failure);
      expect(mapped.isAuth, isTrue);
      expect(mapped.message, contains('sign in'));
    });

    test('without authToken a static AI_API_KEY is still sent', () async {
      String? header;
      final client = aiClientFromConfig(
        const AiConfig(
          provider: AiProvider.proxy,
          baseUrl: 'https://p',
          apiKey: 'static',
        ),
        client: MockClient((req) async {
          header = req.headers['Authorization'];
          return http.Response(jsonEncode({'text': 'ok'}), 200);
        }),
      );
      await client.complete(const AiRequest(prompt: 'x'));
      expect(header, 'Bearer static');
    });
  });

  group('AppException.from keeps user-safe messages', () {
    test('AiFailure: message and kind by code', () {
      final cases = {
        const AiFailure('rate_limited', 'Busy, try soon.'):
            AppErrorKind.rateLimited,
        const AiFailure('content_blocked', 'Try rephrasing.'):
            AppErrorKind.validation,
        const AiFailure('network', "Can't reach the AI."): AppErrorKind.offline,
        const AiFailure('provider_error', 'AI had a problem.'):
            AppErrorKind.server,
      };
      for (final MapEntry(key: failure, value: kind) in cases.entries) {
        final mapped = AppException.from(failure);
        expect(mapped.message, failure.message);
        expect(mapped.kind, kind);
        expect(mapped.cause, same(failure));
      }
    });

    test('a developer-facing not_configured message is not shown to users',
        () {
      final mapped = AppException.from(
        const AiFailure('not_configured', 'Pass AI_PROVIDER with --dart-define.'),
      );
      expect(mapped.message, isNot(contains('dart-define')));
    });

    test('EdgeFunctionFailure', () {
      final limit = AppException.from(
        const EdgeFunctionFailure(
          code: 'limit_reached',
          message: "You've used today's free questions.",
        ),
      );
      expect(limit.message, "You've used today's free questions.");
      expect(limit.isQuotaExceeded, isTrue);
      expect(
        AppException.from(EdgeFunctionFailure.transport('socket')).isOffline,
        isTrue,
      );
    });

    test('LocationException', () {
      final mapped = AppException.from(
        const LocationException(LocationProblem.deniedForever),
      );
      expect(mapped.message, contains('Settings'));
      expect(mapped.kind, AppErrorKind.permission);
    });

    test('unknown errors still get the generic message', () {
      expect(
        AppException.from(StateError('secret internals')).message,
        'Something went wrong. Please try again.',
      );
    });
  });
}
