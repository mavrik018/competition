/// Structured (JSON) replies from any [AiTextClient]: asks in JSON mode,
/// pulls the JSON out of whatever the model wrapped it in (code fences,
/// "Here you go:"), checks required keys, and **asks once more with the
/// error** when the reply is not usable. Plus null-safe readers so parsing
/// a model's map never throws a cast error.
///
/// ```dart
/// final plan = await generateJsonObject(
///   ai,
///   AiRequest(
///     system: 'Plan a study week. Keys: "title" (string), "days" (array of '
///         '{"day": string, "tasks": array of strings}).',
///     prompt: goal,
///   ),
///   requiredKeys: {'title', 'days'},
/// );
/// final title = readString(plan, 'title') ?? 'Your plan';
/// final days = readList(plan, 'days').whereType<Map>().toList();
/// ```
library;

import 'dart:convert';

import 'ai_text_client.dart';

/// The first complete JSON object or array in [reply], or throws
/// [FormatException]. Handles ```json fences and prose around the JSON.
Object extractJson(String reply) {
  final text = reply.trim();
  try {
    final direct = jsonDecode(_stripFence(text));
    if (direct is Map || direct is List) return direct as Object;
  } on FormatException {
    // fall through to scanning
  }
  for (var start = 0; start < text.length; start++) {
    final open = text[start];
    if (open != '{' && open != '[') continue;
    final end = _matchingClose(text, start);
    if (end < 0) continue;
    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is Map || decoded is List) return decoded as Object;
    } on FormatException {
      continue;
    }
  }
  throw FormatException('No JSON object or array in the reply', reply);
}

String _stripFence(String text) => text
    .replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '')
    .replaceFirst(RegExp(r'\s*```$'), '');

int _matchingClose(String text, int start) {
  var depth = 0;
  var inString = false;
  for (var i = start; i < text.length; i++) {
    final c = text[i];
    if (inString) {
      if (c == r'\') {
        i++;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
    } else if (c == '{' || c == '[') {
      depth++;
    } else if (c == '}' || c == ']') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

/// Asks for a JSON object and returns it. [requiredKeys] must be present
/// (non-null); [validate] may return an error sentence for anything else
/// (ranges, allowed values). An unusable reply is sent back to the model
/// with the problem, up to [repairAttempts] times; then throws [AiFailure]
/// (`bad_response`). Transport failures are rethrown immediately.
Future<Map<String, Object?>> generateJsonObject(
  AiTextClient client,
  AiRequest request, {
  Set<String> requiredKeys = const {},
  String? Function(Map<String, Object?> json)? validate,
  int repairAttempts = 1,
}) async {
  final value = await _generate(client, request, repairAttempts, (decoded) {
    if (decoded is! Map) return 'The reply must be a JSON object.';
    final map = decoded.cast<String, Object?>();
    final missing = [
      for (final key in requiredKeys)
        if (map[key] == null) key,
    ];
    if (missing.isNotEmpty) return 'Missing keys: ${missing.join(', ')}.';
    return validate?.call(map);
  });
  return (value as Map).cast<String, Object?>();
}

/// Like [generateJsonObject] for a top-level JSON array (or an object with
/// one array value, e.g. `{"items": [...]}`, which models often return in
/// JSON mode). [minItems] rejects empty lists by default.
Future<List<Object?>> generateJsonList(
  AiTextClient client,
  AiRequest request, {
  int minItems = 1,
  String? Function(List<Object?> items)? validate,
  int repairAttempts = 1,
}) async {
  List<Object?>? asList(Object decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final lists = decoded.values.whereType<List<Object?>>().toList();
      if (lists.length == 1) return lists.single;
    }
    return null;
  }

  final value = await _generate(client, request, repairAttempts, (decoded) {
    final list = asList(decoded);
    if (list == null) return 'The reply must be a JSON array.';
    if (list.length < minItems) return 'Return at least $minItems items.';
    return validate?.call(list);
  });
  return asList(value)!;
}

Future<Object> _generate(
  AiTextClient client,
  AiRequest request,
  int repairAttempts,
  String? Function(Object decoded) problemWith,
) async {
  var current = AiRequest(
    prompt: request.prompt,
    system: request.system,
    history: request.history,
    images: request.images,
    maxTokens: request.maxTokens,
    json: true,
  );
  Object? lastReply;
  String? lastProblem;
  for (var attempt = 0; attempt <= repairAttempts; attempt++) {
    final reply = await client.complete(current);
    lastReply = reply;
    Object? decoded;
    try {
      decoded = extractJson(reply);
      lastProblem = problemWith(decoded);
    } on FormatException {
      lastProblem = 'The reply was not valid JSON.';
    }
    if (lastProblem == null) return decoded!;
    current = current.copyWith(
      history: [
        ...current.history,
        AiMessage.user(current.prompt),
        AiMessage.assistant(reply),
      ],
      prompt:
          '$lastProblem Reply again with only the corrected JSON, no other '
          'text.',
    );
  }
  throw AiFailure(
    'bad_response',
    "The AI's answer was not in the expected format. Please try again.",
    retryable: true,
    cause: '$lastProblem\n$lastReply',
  );
}

// ── Null-safe readers for model output ─────────────────────────────────────

/// A trimmed, non-empty string, or null (numbers and booleans are
/// converted).
String? readString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null || value is Map || value is List) return null;
  final text = '$value'.trim();
  return text.isEmpty ? null : text;
}

/// A number from a number or a numeric string ("12", "12.5", "1,200",
/// "\$12.50"), or null.
num? readNum(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is num) return value;
  if (value is String) {
    return num.tryParse(value.replaceAll(RegExp(r'[^\d.\-]'), ''));
  }
  return null;
}

bool? readBool(Map<String, Object?> json, String key) => switch (json[key]) {
  final bool b => b,
  'true' || 'yes' || 1 => true,
  'false' || 'no' || 0 => false,
  _ => null,
};

/// The list at [key], or empty.
List<Object?> readList(Map<String, Object?> json, String key) =>
    json[key] is List ? json[key]! as List<Object?> : const [];

/// Non-empty strings from the list at [key].
List<String> readStringList(Map<String, Object?> json, String key) => [
  for (final v in readList(json, key))
    if (v != null && '$v'.trim().isNotEmpty) '$v'.trim(),
];

/// A date from an ISO string (`2026-03-04`, `2026-03-04T10:00`), or null.
DateTime? readDate(Map<String, Object?> json, String key) {
  final text = readString(json, key);
  return text == null ? null : DateTime.tryParse(text);
}

/// [value] if it is one of [allowed] (case-insensitive), else null — for
/// categories, statuses and labels the model must choose from.
String? readEnum(
  Map<String, Object?> json,
  String key,
  Iterable<String> allowed,
) {
  final text = readString(json, key)?.toLowerCase();
  if (text == null) return null;
  for (final option in allowed) {
    if (option.toLowerCase() == text) return option;
  }
  return null;
}
