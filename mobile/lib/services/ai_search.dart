// Calls the aiSearch Cloud Function (functions/index.js).
// The app never sees the Gemini key: it sends only the question, and the
// Firebase SDK attaches the signed-in member's ID token automatically, which
// the function verifies before doing anything.
import 'package:cloud_functions/cloud_functions.dart';

class AiSearchResult {
  const AiSearchResult({required this.answer, required this.taskIds, required this.issueIds, required this.memberIds});

  /// Defensive parsing: the server's reply is data from the network, so never assume its shape.
  factory AiSearchResult.fromMap(Map<Object?, Object?> data) {
    List<String> ids(Object? v) => v is List ? v.whereType<String>().toList() : const [];
    return AiSearchResult(
      answer: data['answer'] is String ? data['answer'] as String : '',
      taskIds: ids(data['taskIds']),
      issueIds: ids(data['issueIds']),
      memberIds: ids(data['memberIds']),
    );
  }

  final String answer;
  final List<String> taskIds;
  final List<String> issueIds;
  final List<String> memberIds;
}

// Must match the region in functions/index.js (setGlobalOptions).
final _callable = FirebaseFunctions.instanceFor(region: 'us-central1')
    .httpsCallable('aiSearch', options: HttpsCallableOptions(timeout: const Duration(seconds: 45)));

Future<AiSearchResult> aiSearch(String question) async {
  final result = await _callable.call<Object?>({'query': question});
  final data = result.data;
  if (data is! Map) throw const FormatException('Unexpected reply from AI search');
  return AiSearchResult.fromMap(data);
}
