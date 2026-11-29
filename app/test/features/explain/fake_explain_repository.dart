import 'dart:async';

import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/connections/domain/cancellation.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/data/explain_repository.dart';

import 'plan_fixture.dart';

class FakeExplainRepository implements ExplainRepository {
  List<ExplainMode> modes = [explainEstimate, explainAnalyze];
  final requests = <ExplainRequest>[];
  final sessions = <String>[];
  FutureOr<ExplainResponse> Function(ExplainRequest, CancellationToken)?
  respond;
  Object? optionsError;

  @override
  Future<GetExplainOptionsResponse> getOptions(String sessionId) async {
    sessions.add(sessionId);
    if (optionsError case final error?) throw error;
    return GetExplainOptionsResponse(modes: modes);
  }

  @override
  Future<ExplainResponse> explain(
    ExplainRequest request,
    CancellationToken token,
  ) async {
    requests.add(request);
    return await respond?.call(request, token) ??
        ExplainResponse(plan: fixturePlan(mode: request.mode));
  }
}
