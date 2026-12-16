final _urlPattern = RegExp(r'[A-Za-z][A-Za-z0-9+.-]*://\S+');
final _fileUri = RegExp(r'file://\S*/([^/\s:)]+)');
final _secretPair = RegExp(
  r'''\b(password|passwd|pwd|secret|token|api[_-]?key|authorization|sslpassword)\b\s*[=:]\s*("[^"]*"|'[^']*'|\S+)''',
  caseSensitive: false,
);
final _absolutePath = RegExp(
  r'(?<![\w.:-])/(?:[\w.@-]+/)+[\w.@-]*|[A-Za-z]:\\(?:[\w.@ -]+\\)*[\w.@-]*',
);

const maxStackLines = 40;
const githubIssueUrlLimit = 6000;
const githubIssueBase = 'https://github.com/doubledare704/queravue/issues/new';

String redactCrashText(String text) => text
    .replaceAllMapped(_fileUri, (m) => m[1]!)
    .replaceAll(_urlPattern, '[url]')
    .replaceAllMapped(_secretPair, (m) => '${m[1]}=[redacted]')
    .replaceAll(_absolutePath, '[path]');

/// The error's own message is left out: it may carry SQL or row data.
String buildCrashReport({
  required String source,
  required Object error,
  required StackTrace? stack,
  required DateTime now,
  required String appVersion,
  required String operatingSystem,
}) {
  final stackLines = (stack?.toString() ?? '')
      .trim()
      .split('\n')
      .take(maxStackLines)
      .map(redactCrashText);
  return [
    'Queravue app crash report',
    'time: ${now.toUtc().toIso8601String()}',
    'app: $appVersion',
    'os: ${redactCrashText(operatingSystem)}',
    'source: $source',
    'error: ${error.runtimeType}',
    '',
    'stack:',
    ...stackLines,
    '',
  ].join('\n');
}

Uri githubIssueUri(String report) {
  var body = '```\n$report\n```';
  Uri build() =>
      Uri.parse(githubIssueBase)
          .replace(queryParameters: {'title': 'Crash report', 'body': body});
  while (build().toString().length > githubIssueUrlLimit) {
    body = '${body.substring(0, (body.length * 0.9).floor())}\n…truncated';
  }
  return build();
}
