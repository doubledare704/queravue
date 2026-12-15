import 'dart:convert';

import '../../connections/domain/models.dart';

const mcpServerName = 'queravue';

enum McpClientKind {
  claudeCode('Claude Code'),
  cursor('Cursor');

  const McpClientKind(this.label);
  final String label;

  String get where => switch (this) {
    claudeCode => 'Run in a terminal',
    cursor => 'Add to ~/.cursor/mcp.json',
  };
}

String mcpSetupSnippet(McpClientKind client, {String command = 'queravued'}) =>
    switch (client) {
      McpClientKind.claudeCode =>
        'claude mcp add $mcpServerName -- $command mcp',
      McpClientKind.cursor => const JsonEncoder.withIndent('  ').convert({
        'mcpServers': {
          mcpServerName: {
            'command': command,
            'args': ['mcp'],
          },
        },
      }),
    };

String? mcpAccessLockReason(ConnectionProfile profile) => profile.production
    ? 'Production connections are never served over MCP.'
    : null;

String mcpAccessLabel(McpAccessLevel level) => switch (level) {
  McpAccessLevel.off => 'Off',
  McpAccessLevel.read => 'Read',
  McpAccessLevel.readWrite => 'Read + write',
};
