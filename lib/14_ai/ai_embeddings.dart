/// Embeddings and **semantic search** ("find notes about money worries"
/// matches "budget stress"), with an offline lexical fallback so search
/// keeps working without a key or network.
///
/// * [GeminiEmbeddingClient] — `gemini-embedding-001` (batchEmbedContents).
/// * [OpenAiEmbeddingClient] — `/embeddings` on OpenAI or a compatible API.
/// * [LocalHashEmbedding] — hashed bag-of-words, offline, **not semantic**
///   (matches shared words and word stems only). Label results honestly.
/// * [SemanticIndex] — embeds your items once, ranks them for a query.
///
/// ```dart
/// final index = await SemanticIndex.build(
///   items: notes,
///   textOf: (n) => '${n.title}. ${n.body}',
///   embedder: embeddingClientFromEnvironment(),
/// );
/// final hits = await index.search('money worries', limit: 5);
/// for (final hit in hits) print('${hit.item.title} ${hit.score}');
/// if (index.usedFallback) showLabel('Keyword match (offline)');
/// ```
///
/// Re-build (or [SemanticIndex.add]) when items change. Fine for hundreds
/// to a few thousand items in memory; beyond that use a vector database.
/// Same key-security rules as `ai_providers.dart`.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'ai_providers.dart';
import 'ai_text_client.dart';

abstract interface class EmbeddingClient {
  /// One vector per text, same order. Throws [AiFailure].
  Future<List<List<double>>> embed(List<String> texts);
}

/// Cosine similarity of two vectors (−1…1; 0 when either is all zeros or
/// the lengths differ).
double vectorCosine(List<double> a, List<double> b) {
  if (a.length != b.length || a.isEmpty) return 0;
  var dot = 0.0, na = 0.0, nb = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  if (na == 0 || nb == 0) return 0;
  return dot / (math.sqrt(na) * math.sqrt(nb));
}

/// Offline, deterministic, free: lower-cased words (plus 4-letter
/// prefixes, so "budgets" ≈ "budgeting") hashed into [dimensions] buckets.
/// Finds shared vocabulary, not meaning.
class LocalHashEmbedding implements EmbeddingClient {
  const LocalHashEmbedding({this.dimensions = 2048});

  final int dimensions;

  List<double> embedOne(String text) {
    final vector = List<double>.filled(dimensions, 0);
    final words = RegExp(r"[a-zA-ZÀ-ɏ0-9']+")
        .allMatches(text.toLowerCase())
        .map((m) => m[0]!)
        .where((w) => w.length > 1 && !_stopWords.contains(w));
    for (final word in words) {
      vector[_fnv(word) % dimensions] += 1;
      if (word.length > 4) {
        vector[_fnv('#${word.substring(0, 4)}') % dimensions] += 0.5;
      }
    }
    return vector;
  }

  @override
  Future<List<List<double>>> embed(List<String> texts) async => [
    for (final t in texts) embedOne(t),
  ];

  // 32-bit FNV-1a: stable across runs and platforms (unlike String.hashCode).
  static int _fnv(String s) {
    var hash = 0x811c9dc5;
    for (final unit in s.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  // Common English words carry no topic and only add hash collisions.
  static const _stopWords = {
    'the',
    'and',
    'for',
    'with',
    'from',
    'that',
    'this',
    'are',
    'was',
    'you',
    'your',
    'our',
    'its',
    'of',
    'to',
    'in',
    'on',
    'at',
    'by',
    'is',
    'it',
    'an',
    'or',
    'as',
    'be',
    'my',
    'me',
    'we',
    'do',
    'how',
    'what',
    'can',
  };
}

/// Gemini embeddings via `models/{model}:batchEmbedContents` (100 texts per
/// call).
class GeminiEmbeddingClient extends HttpAiClient implements EmbeddingClient {
  GeminiEmbeddingClient({
    required this.apiKey,
    this.model = 'gemini-embedding-001',
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    super.client,
    super.timeout,
    super.wait,
  });

  final String apiKey;
  final String model;
  final String baseUrl;

  @override
  Future<List<List<double>>> embed(List<String> texts) async {
    final out = <List<double>>[];
    for (var i = 0; i < texts.length; i += 100) {
      final batch = texts.sublist(i, math.min(i + 100, texts.length));
      final body = await postJson(
        Uri.parse('$baseUrl/models/$model:batchEmbedContents'),
        headers: {'x-goog-api-key': apiKey},
        body: {
          'requests': [
            for (final text in batch)
              {
                'model': 'models/$model',
                'content': {
                  'parts': [
                    {'text': text},
                  ],
                },
              },
          ],
        },
      );
      final embeddings = body['embeddings'];
      if (embeddings is! List || embeddings.length != batch.length) {
        throw HttpAiClient.emptyReply(body);
      }
      for (final e in embeddings) {
        out.add(_vector(e is Map ? e['values'] : null, body));
      }
    }
    return out;
  }

  @override
  Future<String> complete(AiRequest request) =>
      throw UnsupportedError('Use GeminiAiClient for text generation');
}

/// OpenAI (or compatible) `POST {baseUrl}/embeddings`.
class OpenAiEmbeddingClient extends HttpAiClient implements EmbeddingClient {
  OpenAiEmbeddingClient({
    required this.apiKey,
    this.model = 'text-embedding-3-small',
    this.baseUrl = 'https://api.openai.com/v1',
    super.client,
    super.timeout,
    super.wait,
  });

  final String apiKey;
  final String model;
  final String baseUrl;

  @override
  Future<List<List<double>>> embed(List<String> texts) async {
    final out = <List<double>>[];
    for (var i = 0; i < texts.length; i += 100) {
      final batch = texts.sublist(i, math.min(i + 100, texts.length));
      final body = await postJson(
        Uri.parse('$baseUrl/embeddings'),
        headers: {if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey'},
        body: {'model': model, 'input': batch},
      );
      final data = body['data'];
      if (data is! List || data.length != batch.length) {
        throw HttpAiClient.emptyReply(body);
      }
      final sorted = [...data.whereType<Map<Object?, Object?>>()]
        ..sort(
          (a, b) =>
              ((a['index'] as num?) ?? 0).compareTo((b['index'] as num?) ?? 0),
        );
      for (final e in sorted) {
        out.add(_vector(e['embedding'], body));
      }
    }
    return out;
  }

  @override
  Future<String> complete(AiRequest request) =>
      throw UnsupportedError('Use OpenAiCompatibleAiClient for text');
}

List<double> _vector(Object? values, Object? body) {
  if (values is! List || values.isEmpty) throw HttpAiClient.emptyReply(body);
  return [for (final v in values) (v as num).toDouble()];
}

/// Gemini or OpenAI embeddings when `AI_PROVIDER` is `gemini` / `openai`
/// (with `AI_API_KEY`; `AI_EMBEDDING_MODEL` optional), otherwise
/// [LocalHashEmbedding].
EmbeddingClient embeddingClientFromEnvironment({http.Client? client}) {
  final config = AiConfig.fromEnvironment();
  const model = String.fromEnvironment('AI_EMBEDDING_MODEL');
  if (config.apiKey.isEmpty) return const LocalHashEmbedding();
  return switch (config.provider) {
    AiProvider.gemini => GeminiEmbeddingClient(
      apiKey: config.apiKey,
      model: model.isEmpty ? 'gemini-embedding-001' : model,
      client: client,
    ),
    AiProvider.openai => OpenAiEmbeddingClient(
      apiKey: config.apiKey,
      model: model.isEmpty ? 'text-embedding-3-small' : model,
      client: client,
    ),
    _ => const LocalHashEmbedding(),
  };
}

class SemanticHit<T> {
  const SemanticHit(this.item, this.score);
  final T item;

  /// Cosine similarity; compare scores within one index only.
  final double score;
}

/// Items with their vectors, searchable by meaning.
class SemanticIndex<T> {
  SemanticIndex._(this._embedder, this._textOf, this.usedFallback);

  /// Embeds every item with [embedder]; if that fails (no network, quota),
  /// the whole index uses [fallback] instead and [usedFallback] is true —
  /// vectors from two models are never mixed.
  static Future<SemanticIndex<T>> build<T>({
    required Iterable<T> items,
    required String Function(T item) textOf,
    required EmbeddingClient embedder,
    EmbeddingClient fallback = const LocalHashEmbedding(),
  }) async {
    final list = items.toList();
    try {
      final index = SemanticIndex<T>._(embedder, textOf, false);
      await index._addAll(list);
      return index;
    } catch (_) {
      final index = SemanticIndex<T>._(fallback, textOf, true);
      await index._addAll(list);
      return index;
    }
  }

  final EmbeddingClient _embedder;
  final String Function(T item) _textOf;

  /// True when the offline fallback is in use (results are keyword-based).
  final bool usedFallback;
  final List<(T, List<double>)> _entries = [];

  int get length => _entries.length;

  Future<void> _addAll(List<T> items) async {
    if (items.isEmpty) return;
    final vectors = await _embedder.embed([for (final i in items) _textOf(i)]);
    for (var i = 0; i < items.length; i++) {
      _entries.add((items[i], vectors[i]));
    }
  }

  /// Adds items (e.g. after a save). Throws [AiFailure] if embedding fails.
  Future<void> add(Iterable<T> items) => _addAll(items.toList());

  /// Removes items matching [test].
  void removeWhere(bool Function(T item) test) =>
      _entries.removeWhere((e) => test(e.$1));

  /// The best [limit] items for [query] with a score ≥ [minScore], best
  /// first. A blank query returns nothing.
  Future<List<SemanticHit<T>>> search(
    String query, {
    int limit = 10,
    double minScore = 0.1,
  }) async {
    if (query.trim().isEmpty || _entries.isEmpty) return const [];
    final q = (await _embedder.embed([query])).single;
    final hits =
        [
            for (final (item, vector) in _entries)
              SemanticHit(item, vectorCosine(q, vector)),
          ].where((h) => h.score >= minScore).toList()
          ..sort((a, b) => b.score.compareTo(a.score));
    return hits.take(limit).toList();
  }
}
