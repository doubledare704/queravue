import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/agent/application/agent_log_reveal.dart';

void main() {
  test('the agent log directory is logs/ in the state dir, not run/', () {
    expect(
      defaultAgentLogDir(
        operatingSystem: 'macos',
        environment: {'HOME': '/Users/u'},
      ),
      '/Users/u/Library/Application Support/Queravue/logs',
    );
    expect(
      defaultAgentLogDir(
        operatingSystem: 'linux',
        environment: {'HOME': '/home/u', 'XDG_RUNTIME_DIR': '/run/user/1'},
      ),
      '/home/u/.local/state/Queravue/logs',
    );
    expect(
      defaultAgentLogDir(
        operatingSystem: 'linux',
        environment: {'QUERAVUE_STATE_DIR': '/s'},
      ),
      '/s/logs',
    );
  });
}
