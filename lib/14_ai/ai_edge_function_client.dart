/// [AiTextClient] over a **Supabase Edge Function** (default `ai-complete`,
/// sample in `supabase/functions/ai-complete/index.ts`). The model key
/// lives in the function's secrets; the app only sends the user's JWT.
///
/// Use this when the app already uses Supabase. Otherwise use
/// `ProxyAiClient` (your own backend) or a direct provider client from
/// `ai_providers.dart`.
///
/// ```dart
/// aiTextClientProvider.overrideWithValue(
///   EdgeFunctionAiClient(EdgeFunctionClient.supabase(Supabase.instance.client)),
/// );
/// ```
library;

import '../10_backend/edge_function_client.dart';
import 'ai_text_client.dart';

/// Calls the `ai-complete` Edge Function (or [functionName]), which returns
/// `{ok: true, data: {text: "..."}}`. [EdgeFunctionFailure]s are converted
/// to [AiFailure]s with the same code.
class EdgeFunctionAiClient implements AiTextClient {
  EdgeFunctionAiClient(this._functions, {this.functionName = 'ai-complete'});

  final EdgeFunctionClient _functions;
  final String functionName;

  @override
  Future<String> complete(AiRequest request) async {
    try {
      return await _functions.call(
        functionName,
        body: request.toJson(),
        parse: (data) => data['text']! as String,
      );
    } on EdgeFunctionFailure catch (f) {
      throw AiFailure(
        f.code == 'transport' ? 'network' : f.code,
        f.message,
        retryable: f.retryable,
        cause: f,
      );
    }
  }
}
