/// Принятое решение из `user.status`.
class CodeforcesSolve {
  const CodeforcesSolve({
    required this.key,
    required this.title,
    required this.url,
    required this.solvedAt,
    this.rating,
    this.tags = const [],
  });

  /// null, если посылка не принята или ответ неполон.
  static CodeforcesSolve? tryParse(Map<String, dynamic> json) {
    if (json['verdict'] != 'OK') return null;
    final problem = json['problem'];
    final seconds = json['creationTimeSeconds'];
    if (problem is! Map<String, dynamic> || seconds is! int) return null;
    final contestId = problem['contestId'];
    final index = problem['index'];
    if (index is! String) return null;
    // У задач из архива acmsguru нет contestId.
    if (contestId is! int) return null;
    final isGym = contestId >= 100000;
    return CodeforcesSolve(
      key: codeforcesKey(contestId, index),
      title: '$contestId$index. ${problem['name'] ?? ''}'.trim(),
      url: isGym
          ? 'https://codeforces.com/gym/$contestId/problem/$index'
          : 'https://codeforces.com/contest/$contestId/problem/$index',
      solvedAt: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      rating: problem['rating'] is int ? problem['rating'] as int : null,
      tags: [
        if (problem['tags'] case final List<dynamic> tags)
          ...tags.whereType<String>(),
      ],
    );
  }

  final String key;
  final String title;
  final String url;
  final DateTime solvedAt;
  final int? rating;
  final List<String> tags;
}

String codeforcesKey(int contestId, String index) =>
    'cf:$contestId-${index.toUpperCase()}';

/// Ключ задачи из ссылки любого вида: contest, problemset или gym.
String? codeforcesKeyFromUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.host.endsWith('codeforces.com')) return null;
  final match = RegExp(
    r'^/(?:contest|gym)/(\d+)/problem/(\w+)|^/problemset/problem/(\d+)/(\w+)',
  ).firstMatch(uri.path);
  if (match == null) return null;
  final contest = match[1] ?? match[3];
  final index = match[2] ?? match[4];
  if (contest == null || index == null) return null;
  return codeforcesKey(int.parse(contest), index);
}
