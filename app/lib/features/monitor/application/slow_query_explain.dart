import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../explain/domain/mongo_explain_target.dart';
import '../domain/monitor_models.dart';

sealed class SlowQueryExplainRoute {
  const SlowQueryExplainRoute();
}

final class ExplainInPlanView extends SlowQueryExplainRoute {
  const ExplainInPlanView(this.target);
  final ExplainTarget target;
}

final class OpenInEditor extends SlowQueryExplainRoute {
  const OpenInEditor({this.notice});
  final String? notice;
}

final _literalsAndComments = RegExp(
  r''''(?:[^']|'')*'|"(?:[^"]|"")*"|`[^`]*`|--[^\n]*|/\*[\s\S]*?\*/|(\$[A-Za-z_]*\$)[\s\S]*?\1''',
);
final _placeholder = RegExp(
  r'\$\d+|\?(?![|&])|(?<![:\w@]):[A-Za-z_]\w*|(?<![@\w])@[A-Za-z_]\w*',
);

bool hasPlaceholders(String sql) =>
    _placeholder.hasMatch(sql.replaceAll(_literalsAndComments, ' '));

const normalisedTextNotice =
    'Only normalised text is available. Fill in the values, then explain it.';

SlowQueryExplainRoute routeSlowQueryExplain({
  required SlowQueryEntry query,
  required bool canExplain,
  required bool isSqlConnection,
}) {
  if (!canExplain) return const OpenInEditor();
  if (isSqlConnection) {
    if (query.sample.isEmpty && hasPlaceholders(query.text)) {
      return const OpenInEditor(notice: normalisedTextNotice);
    }
    final text = query.displayText.trim();
    if (text.isEmpty) return const OpenInEditor();
    return ExplainInPlanView(
      ExplainTarget(
        sql: SqlExplainTarget(text: text, database: query.database),
      ),
    );
  }
  final target = mongoProfilerExplainTarget(
    query.displayText,
    query.database,
    query.collection,
  );
  return target == null ? const OpenInEditor() : ExplainInPlanView(target);
}
