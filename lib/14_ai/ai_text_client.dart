/// The core AI seam: one request type, one interface ("send a prompt, get
/// text back"), one failure type, and a fake for tests and offline demos.
///
/// **This file has no backend dependency.** Real clients live next to it:
/// * `ai_providers.dart` — Gemini, OpenAI-compatible (OpenAI, Groq,
///   OpenRouter, Ollama…), Anthropic Claude, or **your own proxy** over
///   HTTP, chosen with `--dart-define` (`aiClientFromEnvironment()`).
/// * `ai_edge_function_client.dart` — a Supabase Edge Function.
///
/// Everything in `13_smart_features` is rule-based and works offline; use
/// this layer where a language model genuinely adds something, and pair it
/// with a rule-based fallback (`ai_assistant.dart` does this for you).
///
/// ```dart
/// // main.dart — real provider when configured, scripted fake otherwise
/// ProviderScope(overrides: [
///   aiTextClientProvider.overrideWithValue(aiClientFromEnvironment()),
/// ], child: const App());
///
/// // anywhere
/// final reply = await ref.read(aiTextClientProvider).complete(
///   AiRequest(system: 'You are a helpful tutor.', prompt: question),
/// );
/// ```
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../10_backend/app_exception.dart';

/// An image sent with a request (vision / OCR / receipt reading).
@immutable
class AiImage {
  const AiImage(this.bytes, {this.mimeType = 'image/jpeg'});

  final Uint8List bytes;

  /// `image/jpeg`, `image/png` or `image/webp`.
  final String mimeType;

  String get base64 => base64Encode(bytes);

  Map<String, Object?> toJson() => {'mimeType': mimeType, 'data': base64};
}

enum AiRole { user, assistant }

/// One earlier turn of a conversation (for chat).
@immutable
class AiMessage {
  const AiMessage(this.role, this.text);
  const AiMessage.user(this.text) : role = AiRole.user;
  const AiMessage.assistant(this.text) : role = AiRole.assistant;

  final AiRole role;
  final String text;

  Map<String, Object?> toJson() => {'role': role.name, 'text': text};
}

/// What to ask the model.
@immutable
class AiRequest {
  const AiRequest({
    required this.prompt,
    this.system,
    this.history = const [],
    this.images = const [],
    this.maxTokens = 1024,
    this.json = false,
  });

  /// The newest user turn. Put untrusted user content here, never in
  /// [system].
  final String prompt;

  /// Instructions: role, rules, output format.
  final String? system;

  /// Earlier turns, oldest first, ending with an assistant turn (or empty).
  final List<AiMessage> history;

  /// Images attached to [prompt] (needs a vision-capable model).
  final List<AiImage> images;

  /// Upper bound for the reply. Keep it generous: reasoning models spend
  /// part of it thinking, and a reply cut off mid-JSON fails validation.
  final int maxTokens;

  /// Ask for a JSON reply (provider JSON mode where available).
  final bool json;

  /// Wire format of the proxy / Edge Function contract (see
  /// `backend_snippets/ai_proxy_fastapi`).
  Map<String, Object?> toJson() => {
    'prompt': prompt,
    if (system != null) 'system': system,
    if (history.isNotEmpty) 'history': [for (final m in history) m.toJson()],
    if (images.isNotEmpty) 'images': [for (final i in images) i.toJson()],
    'maxTokens': maxTokens,
    if (json) 'json': true,
  };

  AiRequest copyWith({
    String? prompt,
    List<AiMessage>? history,
    int? maxTokens,
  }) => AiRequest(
    prompt: prompt ?? this.prompt,
    system: system,
    history: history ?? this.history,
    images: images,
    maxTokens: maxTokens ?? this.maxTokens,
    json: json,
  );
}

/// Every AI failure, with a [message] that is safe to show.
///
/// Codes: `not_configured`, `invalid_request`, `unauthorized`,
/// `rate_limited`, `timeout`, `network`, `content_blocked`,
/// `provider_error`, `bad_response`.
@immutable
class AiFailure implements Exception, UserFacingError {
  const AiFailure(
    this.code,
    this.message, {
    this.retryable = false,
    this.cause,
  });

  final String code;
  final String message;
  final bool retryable;

  /// The original error or response body — for logs only.
  final Object? cause;

  /// [message], except for `not_configured`, whose text is meant for the
  /// developer (it names `--dart-define` flags).
  @override
  String get userMessage => code == 'not_configured'
      ? 'AI features are not available right now.'
      : message;

  @override
  AppErrorKind get errorKind => switch (code) {
    'network' || 'timeout' || 'transport' => AppErrorKind.offline,
    'unauthorized' => AppErrorKind.auth,
    'rate_limited' => AppErrorKind.rateLimited,
    'limit_reached' || 'quota_exceeded' => AppErrorKind.quotaExceeded,
    'content_blocked' || 'invalid_request' => AppErrorKind.validation,
    'provider_error' ||
    'provider_timeout' ||
    'bad_response' => AppErrorKind.server,
    _ => AppErrorKind.unknown,
  };

  @override
  String toString() => 'AiFailure($code: $message)';
}

abstract interface class AiTextClient {
  /// The model's reply text. Throws [AiFailure] on any failure.
  Future<String> complete(AiRequest request);
}

/// A test/demo double that answers with [respond] and records every
/// request. **Not a model** — replies are whatever you script; say so if
/// you show it to judges.
class FakeAiTextClient implements AiTextClient {
  FakeAiTextClient(this.respond, {this.delay = Duration.zero});

  /// Always fails with [failure] — for testing fallbacks.
  factory FakeAiTextClient.failing([
    AiFailure failure = const AiFailure(
      'provider_error',
      'The AI service is unavailable.',
      retryable: true,
    ),
  ]) => FakeAiTextClient((_) => throw failure);

  /// Echo-style demo replies so screens work before a key is configured.
  factory FakeAiTextClient.demo() => FakeAiTextClient(
    (req) => req.json
        ? '{}'
        : 'Demo mode (no AI provider configured). You said: '
              '"${req.prompt.length > 120 ? '${req.prompt.substring(0, 120)}…' : req.prompt}"',
    delay: const Duration(milliseconds: 400),
  );

  final FutureOr<String> Function(AiRequest request) respond;
  final Duration delay;
  final List<AiRequest> requests = [];

  @override
  Future<String> complete(AiRequest request) async {
    requests.add(request);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return respond(request);
  }
}

/// Override in `main()`: `aiClientFromEnvironment()` (ai_providers.dart),
/// an `EdgeFunctionAiClient`, or a [FakeAiTextClient] in tests.
final aiTextClientProvider = Provider<AiTextClient>(
  (ref) => throw UnimplementedError(
    'Override aiTextClientProvider in ProviderScope, e.g. '
    'aiTextClientProvider.overrideWithValue(aiClientFromEnvironment()).',
  ),
);
