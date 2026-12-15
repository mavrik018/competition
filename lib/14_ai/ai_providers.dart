/// Real [AiTextClient]s over plain HTTP (`package:http`, every platform):
/// Google Gemini, any OpenAI-compatible API (OpenAI, Groq, OpenRouter,
/// DeepSeek, Together, a local Ollama…), Anthropic Claude, and **your own
/// backend proxy** — plus [aiClientFromEnvironment], which picks one from
/// `--dart-define` values and falls back to a demo fake when none is set,
/// so the app always runs.
///
/// ```bash
/// # Recommended for anything you distribute: your backend holds the key
/// flutter run --dart-define=AI_PROVIDER=proxy --dart-define=AI_BASE_URL=http://10.0.2.2:8000/ai/complete
/// # Quick local demo only (the key is compiled into the app — see below)
/// flutter run --dart-define=AI_PROVIDER=gemini --dart-define=AI_API_KEY=...
/// ```
/// ```dart
/// ProviderScope(overrides: [
///   aiTextClientProvider.overrideWithValue(aiClientFromEnvironment(
///     authToken: auth.accessToken,            // proxy: the user's session token,
///     onUnauthorized: auth.handleUnauthorized, // read (and refreshed) per call
///   )),
/// ], child: const App());
/// ```
///
/// **Security.** A key passed with `--dart-define` is embedded in the
/// build and can be extracted from any APK/IPA/web bundle. Use direct
/// provider keys only for local demos on your own device, with a spending
/// cap on the key. Anything you hand to other people must go through a
/// server you control: `ProxyAiClient` + `backend_snippets/ai_proxy_fastapi`
/// (or the Supabase Edge Function in `supabase/functions/ai-complete`).
///
/// Failures are [AiFailure]s: timeouts, no network, bad key (401/403),
/// unknown model (404), rate limits (429, retried once), provider outages
/// (5xx, retried once), blocked content, and unreadable replies.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'ai_text_client.dart';

// ── Configuration ───────────────────────────────────────────────────────────

enum AiProvider {
  gemini,
  openai,
  groq,
  openrouter,
  anthropic,

  /// Any other OpenAI-compatible endpoint (set AI_BASE_URL and AI_MODEL).
  openaiCompatible,

  /// Your own backend speaking the proxy contract (set AI_BASE_URL).
  proxy,

  /// Scripted demo replies; no network.
  fake,
}

/// Which provider, key, model and URL to use. Read from `--dart-define`
/// with [AiConfig.fromEnvironment], or build one in code.
@immutable
class AiConfig {
  const AiConfig({
    required this.provider,
    this.apiKey = '',
    this.model = '',
    this.baseUrl = '',
    this.timeout = const Duration(seconds: 45),
  });

  /// `AI_PROVIDER` (gemini | openai | groq | openrouter | anthropic |
  /// openai_compatible | proxy | fake), `AI_API_KEY`, `AI_MODEL`,
  /// `AI_BASE_URL`. A missing or unknown provider means [AiProvider.fake].
  factory AiConfig.fromEnvironment() => AiConfig(
    provider: parseProvider(const String.fromEnvironment('AI_PROVIDER')),
    apiKey: const String.fromEnvironment('AI_API_KEY'),
    model: const String.fromEnvironment('AI_MODEL'),
    baseUrl: const String.fromEnvironment('AI_BASE_URL'),
  );

  final AiProvider provider;
  final String apiKey;
  final String model;
  final String baseUrl;
  final Duration timeout;

  static AiProvider parseProvider(String name) =>
      switch (name.trim().toLowerCase().replaceAll('-', '_')) {
        'gemini' || 'google' => AiProvider.gemini,
        'openai' => AiProvider.openai,
        'groq' => AiProvider.groq,
        'openrouter' => AiProvider.openrouter,
        'anthropic' || 'claude' => AiProvider.anthropic,
        'openai_compatible' || 'ollama' => AiProvider.openaiCompatible,
        'proxy' || 'backend' => AiProvider.proxy,
        _ => AiProvider.fake,
      };

  /// Whether a real client can be built from this config.
  bool get isConfigured => switch (provider) {
    AiProvider.fake => false,
    AiProvider.proxy || AiProvider.openaiCompatible => baseUrl.isNotEmpty,
    _ => apiKey.isNotEmpty,
  };

  /// Defaults are aliases or long-lived ids; check the provider's model
  /// list and pass AI_MODEL when you need a specific one.
  String get resolvedModel => model.isNotEmpty
      ? model
      : switch (provider) {
          AiProvider.gemini => 'gemini-flash-lite-latest',
          AiProvider.openai => 'gpt-4o-mini',
          AiProvider.groq => 'llama-3.3-70b-versatile',
          AiProvider.openrouter => 'openrouter/auto',
          AiProvider.anthropic => 'claude-opus-5-5',
          _ => '',
        };

  String get resolvedBaseUrl => baseUrl.isNotEmpty
      ? baseUrl
      : switch (provider) {
          AiProvider.gemini => 'https://generativelanguage.googleapis.com/v1beta',
          AiProvider.openai => 'https://api.openai.com/v1',
          AiProvider.groq => 'https://api.groq.com/openai/v1',
          AiProvider.openrouter => 'https://openrouter.ai/api/v1',
          AiProvider.anthropic => 'https://api.anthropic.com/v1',
          _ => '',
        };
}

/// Builds the client for [config]. Throws [AiFailure] (`not_configured`)
/// when the config is incomplete — use [aiClientFromEnvironment] for a
/// never-throwing version.
///
/// For [AiProvider.proxy], [authToken] is called before **every** request,
/// so pass the session's getter (e.g. `TokenAuthService.accessToken`, or
/// `() async => supabase.auth.currentSession?.accessToken`): sign-in,
/// sign-out and token refreshes are picked up automatically. Without it, a
/// static `AI_API_KEY` is sent as the bearer token (if set).
/// [onUnauthorized] runs when the proxy answers 401 (e.g. sign the user out).
AiTextClient aiClientFromConfig(
  AiConfig config, {
  http.Client? client,
  Future<String?> Function()? authToken,
  void Function()? onUnauthorized,
}) {
  if (!config.isConfigured) {
    throw const AiFailure(
      'not_configured',
      'AI is not configured. Pass AI_PROVIDER and AI_API_KEY (or AI_BASE_URL '
          'for a proxy) with --dart-define.',
    );
  }
  final model = config.resolvedModel;
  final base = config.resolvedBaseUrl;
  return switch (config.provider) {
    AiProvider.gemini => GeminiAiClient(
      apiKey: config.apiKey,
      model: model,
      baseUrl: base,
      client: client,
      timeout: config.timeout,
    ),
    AiProvider.anthropic => AnthropicAiClient(
      apiKey: config.apiKey,
      model: model,
      baseUrl: base,
      client: client,
      timeout: config.timeout,
    ),
    AiProvider.proxy => ProxyAiClient(
      url: base,
      client: client,
      timeout: config.timeout,
      authToken:
          authToken ??
          (config.apiKey.isEmpty ? null : () async => config.apiKey),
      onUnauthorized: onUnauthorized,
    ),
    AiProvider.fake => FakeAiTextClient.demo(),
    _ => OpenAiCompatibleAiClient(
      apiKey: config.apiKey,
      model: model,
      baseUrl: base,
      client: client,
      timeout: config.timeout,
      maxTokensField: config.provider == AiProvider.openai
          ? 'max_completion_tokens'
          : 'max_tokens',
    ),
  };
}

/// The client described by `--dart-define`, or [fallback] (default: a
/// labelled demo fake) when nothing is configured. Never throws.
/// [authToken] / [onUnauthorized]: see [aiClientFromConfig] (proxy only).
AiTextClient aiClientFromEnvironment({
  AiTextClient? fallback,
  Future<String?> Function()? authToken,
  void Function()? onUnauthorized,
}) {
  final config = AiConfig.fromEnvironment();
  if (!config.isConfigured) {
    debugPrint(
      'AI: no provider configured — using demo replies. Set AI_PROVIDER / '
      'AI_API_KEY / AI_BASE_URL with --dart-define for a real model.',
    );
    return fallback ?? FakeAiTextClient.demo();
  }
  return aiClientFromConfig(
    config,
    authToken: authToken,
    onUnauthorized: onUnauthorized,
  );
}

// ── Shared HTTP plumbing ────────────────────────────────────────────────────

/// POSTs JSON with a timeout, maps HTTP failures to [AiFailure], and
/// retries rate limits and provider errors [maxRetries] times.
abstract class HttpAiClient implements AiTextClient {
  HttpAiClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 45),
    this.maxRetries = 1,
    this.minOutputTokens = 2048,
    Future<void> Function(Duration delay)? wait,
  }) : _client = client ?? http.Client(),
       _wait = wait ?? Future<void>.delayed;

  final http.Client _client;
  final Duration timeout;
  final int maxRetries;

  /// Reasoning models spend output tokens on thinking; a tiny limit (e.g.
  /// 10 for a one-word label) can leave nothing for the answer. Requests
  /// are raised to at least this.
  final int minOutputTokens;
  final Future<void> Function(Duration delay) _wait;

  int outputTokens(AiRequest request) =>
      math.max(request.maxTokens, minOutputTokens);

  /// The system text, with a JSON reminder in JSON mode (OpenAI's JSON mode
  /// requires the word "JSON" in the messages).
  static String? systemFor(AiRequest request) {
    if (!request.json) return request.system;
    const rule = 'Reply with a single valid JSON value only, no prose.';
    return request.system == null ? rule : '${request.system}\n$rule';
  }

  Future<Map<String, Object?>> postJson(
    Uri uri, {
    required Object body,
    Map<String, String> headers = const {},
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await _postOnce(uri, body, headers);
      } on AiFailure catch (failure) {
        final retry =
            attempt < maxRetries &&
            (failure.code == 'rate_limited' ||
                failure.code == 'provider_error');
        if (!retry) rethrow;
        await _wait(Duration(milliseconds: 800 * (1 << attempt)));
      }
    }
  }

  Future<Map<String, Object?>> _postOnce(
    Uri uri,
    Object body,
    Map<String, String> headers,
  ) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json', ...headers},
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException catch (e) {
      throw AiFailure(
        'timeout',
        'The AI took too long to respond. Please try again.',
        retryable: true,
        cause: e,
      );
    } on http.ClientException catch (e) {
      throw AiFailure(
        'network',
        "Can't reach the AI service. Check your connection.",
        retryable: true,
        cause: e,
      );
    }

    Object? decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    } on FormatException {
      decoded = response.body;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded is Map<String, Object?>) return decoded;
      throw AiFailure(
        'bad_response',
        'The AI service sent a response we could not read.',
        retryable: true,
        cause: decoded,
      );
    }
    throw failureFor(response.statusCode, decoded);
  }

  /// Maps an error status to a failure. Provider text goes to [AiFailure.cause]
  /// (it can mention keys or internals), not to the user.
  AiFailure failureFor(int status, Object? body) => switch (status) {
    401 || 403 => AiFailure(
      'unauthorized',
      'The AI service rejected the credentials. Check the API key.',
      cause: body,
    ),
    404 => AiFailure(
      'invalid_request',
      'The AI model or endpoint was not found. Check AI_MODEL / AI_BASE_URL.',
      cause: body,
    ),
    429 => AiFailure(
      'rate_limited',
      'The AI service is busy or the quota is used up. Try again shortly.',
      retryable: true,
      cause: body,
    ),
    >= 500 => AiFailure(
      'provider_error',
      'The AI service had a problem. Please try again.',
      retryable: true,
      cause: body,
    ),
    _ => AiFailure(
      'invalid_request',
      'The AI service rejected the request.',
      cause: body,
    ),
  };

  static AiFailure emptyReply(Object? body, {bool cutOff = false}) => AiFailure(
    'bad_response',
    cutOff
        ? 'The AI reply was cut off. Try a shorter request.'
        : 'The AI returned an empty reply. Please try again.',
    retryable: true,
    cause: body,
  );

  static const blocked = AiFailure(
    'content_blocked',
    "The AI declined to answer this request. Try rephrasing it.",
  );

  void close() => _client.close();
}

// ── Google Gemini ───────────────────────────────────────────────────────────

/// Gemini `models/{model}:generateContent` (text, JSON mode, images).
class GeminiAiClient extends HttpAiClient {
  GeminiAiClient({
    required this.apiKey,
    this.model = 'gemini-flash-lite-latest',
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    super.client,
    super.timeout,
    super.maxRetries,
    super.wait,
  });

  final String apiKey;
  final String model;
  final String baseUrl;

  Map<String, Object?> buildBody(AiRequest request) {
    final system = HttpAiClient.systemFor(request);
    return {
      'contents': [
        for (final m in request.history)
          {
            'role': m.role == AiRole.user ? 'user' : 'model',
            'parts': [
              {'text': m.text},
            ],
          },
        {
          'role': 'user',
          'parts': [
            for (final image in request.images)
              {
                'inlineData': {'mimeType': image.mimeType, 'data': image.base64},
              },
            {'text': request.prompt},
          ],
        },
      ],
      if (system != null)
        'systemInstruction': {
          'parts': [
            {'text': system},
          ],
        },
      'generationConfig': {
        'maxOutputTokens': outputTokens(request),
        if (request.json) 'responseMimeType': 'application/json',
      },
    };
  }

  @override
  Future<String> complete(AiRequest request) async {
    final body = await postJson(
      Uri.parse('$baseUrl/models/$model:generateContent'),
      headers: {'x-goog-api-key': apiKey},
      body: buildBody(request),
    );
    return parseReply(body);
  }

  static String parseReply(Map<String, Object?> body) {
    final feedback = body['promptFeedback'];
    if (feedback is Map && feedback['blockReason'] != null) {
      throw HttpAiClient.blocked;
    }
    final candidates = body['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw HttpAiClient.emptyReply(body);
    }
    final first = candidates.first;
    final finish = first is Map ? first['finishReason'] : null;
    if (const {
      'SAFETY',
      'PROHIBITED_CONTENT',
      'BLOCKLIST',
      'SPII',
    }.contains(finish)) {
      throw HttpAiClient.blocked;
    }
    final content = first is Map ? first['content'] : null;
    final parts = content is Map ? content['parts'] : null;
    final text = [
      if (parts is List)
        for (final p in parts)
          if (p is Map && p['text'] is String && p['thought'] != true)
            p['text']! as String,
    ].join().trim();
    if (text.isEmpty) {
      throw HttpAiClient.emptyReply(body, cutOff: finish == 'MAX_TOKENS');
    }
    return text;
  }
}

// ── OpenAI-compatible (OpenAI, Groq, OpenRouter, DeepSeek, Ollama…) ────────

/// `POST {baseUrl}/chat/completions`. Images are sent as data URLs (needs a
/// vision model). An empty [apiKey] sends no Authorization header (Ollama).
class OpenAiCompatibleAiClient extends HttpAiClient {
  OpenAiCompatibleAiClient({
    required this.apiKey,
    required this.model,
    this.baseUrl = 'https://api.openai.com/v1',
    this.maxTokensField = 'max_tokens',
    this.extraHeaders = const {},
    super.client,
    super.timeout,
    super.maxRetries,
    super.wait,
  });

  final String apiKey;
  final String model;
  final String baseUrl;

  /// `max_completion_tokens` for OpenAI's newer models, `max_tokens` for
  /// most compatible servers.
  final String maxTokensField;
  final Map<String, String> extraHeaders;

  Map<String, Object?> buildBody(AiRequest request) {
    final system = HttpAiClient.systemFor(request);
    return {
      'model': model,
      'messages': [
        if (system != null) {'role': 'system', 'content': system},
        for (final m in request.history)
          {'role': m.role.name, 'content': m.text},
        {
          'role': 'user',
          'content': request.images.isEmpty
              ? request.prompt
              : [
                  {'type': 'text', 'text': request.prompt},
                  for (final image in request.images)
                    {
                      'type': 'image_url',
                      'image_url': {
                        'url': 'data:${image.mimeType};base64,${image.base64}',
                      },
                    },
                ],
        },
      ],
      maxTokensField: outputTokens(request),
      if (request.json) 'response_format': {'type': 'json_object'},
    };
  }

  @override
  Future<String> complete(AiRequest request) async {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final body = await postJson(
      Uri.parse('$base/chat/completions'),
      headers: {
        if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
        ...extraHeaders,
      },
      body: buildBody(request),
    );
    return parseReply(body);
  }

  static String parseReply(Map<String, Object?> body) {
    final choices = body['choices'];
    if (choices is! List || choices.isEmpty) {
      throw HttpAiClient.emptyReply(body);
    }
    final choice = choices.first;
    final message = choice is Map ? choice['message'] : null;
    final finish = choice is Map ? choice['finish_reason'] : null;
    if (finish == 'content_filter' ||
        (message is Map && message['refusal'] != null)) {
      throw HttpAiClient.blocked;
    }
    final content = message is Map ? message['content'] : null;
    final text = switch (content) {
      final String s => s,
      final List<Object?> parts => [
        for (final p in parts)
          if (p is Map && p['text'] is String) p['text']! as String,
      ].join(),
      _ => '',
    }.trim();
    if (text.isEmpty) {
      throw HttpAiClient.emptyReply(body, cutOff: finish == 'length');
    }
    return text;
  }
}

// ── Anthropic Claude ────────────────────────────────────────────────────────

/// Anthropic Messages API (`POST {baseUrl}/messages`). Sends no sampling
/// parameters (API version 2026-10-21 rejects them). On the web, browser
/// access is enabled with Anthropic's direct-browser header — demo only.
class AnthropicAiClient extends HttpAiClient {
  AnthropicAiClient({
    required this.apiKey,
    this.model = 'claude-opus-5-5',
    this.baseUrl = 'https://api.anthropic.com/v1',
    super.client,
    super.timeout,
    super.maxRetries,
    super.wait,
  });

  final String apiKey;
  final String model;
  final String baseUrl;

  static const apiVersion = '2026-10-21';

  Map<String, Object?> buildBody(AiRequest request) {
    final system = HttpAiClient.systemFor(request);
    return {
      'model': model,
      'max_tokens': outputTokens(request),
      'system': ?system,
      'messages': [
        for (final m in request.history)
          {'role': m.role.name, 'content': m.text},
        {
          'role': 'user',
          'content': [
            for (final image in request.images)
              {
                'type': 'image',
                'source': {
                  'type': 'base64',
                  'media_type': image.mimeType,
                  'data': image.base64,
                },
              },
            {'type': 'text', 'text': request.prompt},
          ],
        },
      ],
    };
  }

  @override
  Future<String> complete(AiRequest request) async {
    final body = await postJson(
      Uri.parse('$baseUrl/messages'),
      headers: {
        'x-api-key': apiKey,
        'anthropic-version': apiVersion,
        if (kIsWeb) 'anthropic-dangerous-direct-browser-access': 'true',
      },
      body: buildBody(request),
    );
    return parseReply(body);
  }

  static String parseReply(Map<String, Object?> body) {
    final stop = body['stop_reason'];
    if (stop == 'refusal') throw HttpAiClient.blocked;
    final content = body['content'];
    final text = [
      if (content is List)
        for (final block in content)
          if (block is Map && block['type'] == 'text' && block['text'] is String)
            block['text']! as String,
    ].join().trim();
    if (text.isEmpty) {
      throw HttpAiClient.emptyReply(body, cutOff: stop == 'max_tokens');
    }
    return text;
  }

  @override
  AiFailure failureFor(int status, Object? body) => status == 529
      ? AiFailure(
          'provider_error',
          'The AI service is overloaded. Please try again.',
          retryable: true,
          cause: body,
        )
      : super.failureFor(status, body);
}

// ── Your own backend ────────────────────────────────────────────────────────

/// POSTs `AiRequest.toJson()` to your server, which calls the model with a
/// key it keeps secret. Accepts `{"text": "..."}` or the envelope
/// `{"ok": true, "data": {"text": "..."}}` / `{"ok": false, "error":
/// {"code", "message", "retryable"}}` — the contract of
/// `backend_snippets/ai_proxy_fastapi` and `supabase/functions/ai-complete`.
class ProxyAiClient extends HttpAiClient {
  ProxyAiClient({
    required this.url,
    this.authToken,
    this.onUnauthorized,
    super.client,
    super.timeout,
    super.maxRetries,
    super.wait,
  }) : super(minOutputTokens: 0); // the server applies its own floor

  /// Full endpoint, e.g. `https://api.myapp.com/ai/complete`.
  final String url;

  /// The signed-in user's token (e.g. `TokenAuthService.accessToken`).
  /// Called before every request, so refreshed tokens are used.
  final Future<String?> Function()? authToken;

  /// Called when the server answers 401 (session expired or signed out).
  final void Function()? onUnauthorized;

  @override
  Future<String> complete(AiRequest request) async {
    final token = await authToken?.call();
    final body = await postJson(
      Uri.parse(url),
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
      body: request.toJson(),
    );
    return parseReply(body);
  }

  static String parseReply(Map<String, Object?> body) {
    if (body['ok'] == false) throw _envelopeFailure(body) ?? HttpAiClient.emptyReply(body);
    final data = body['ok'] == true ? body['data'] : body;
    final text = data is Map ? data['text'] : null;
    if (text is! String || text.trim().isEmpty) {
      throw HttpAiClient.emptyReply(body);
    }
    return text.trim();
  }

  static AiFailure? _envelopeFailure(Object? body) {
    final error = body is Map ? body['error'] : null;
    if (error is! Map) return null;
    return AiFailure(
      '${error['code'] ?? 'provider_error'}',
      error['message'] is String
          ? error['message']! as String
          : 'The AI service had a problem. Please try again.',
      retryable: error['retryable'] == true,
      cause: body,
    );
  }

  /// Your server writes the user-facing message, so it is shown as-is. A
  /// 401 means the user's session (not an API key) was refused.
  @override
  AiFailure failureFor(int status, Object? body) {
    if (status == 401) {
      onUnauthorized?.call();
      return AiFailure(
        'unauthorized',
        'Your session has expired. Please sign in again.',
        cause: body,
      );
    }
    return _envelopeFailure(body) ?? super.failureFor(status, body);
  }
}
