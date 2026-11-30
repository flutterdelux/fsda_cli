import '../../domain/params/workspace_param.dart';
import '../../infrastructure/services/agent_service.dart';
import 'wrapper/workspace_guard_command.dart';

class AgentCommand extends WorkspaceGuardCommand {
  final AgentService _agentService;

  AgentCommand({
    required AgentService agentService,
    required super.configService,
    required super.logger,
    required super.reportService,
    required super.directoryService,
  }) : _agentService = agentService;

  @override
  String get name => 'agent';

  @override
  String get description =>
      'Downloads and sets up FSDA architecture & CLI documentation bundles for IDE AI agents.';

  @override
  String get invocation => 'fsda $name';

  @override
  Future<int> handle(WorkspaceParam workspace) async {
    final rest = argResults?.rest ?? [];
    if (rest.isNotEmpty) {
      logger.error('Invalid command.');
      logger.log('Usage: $invocation');
      return errorUsage;
    }

    final progress = logger.progress(
      'Setting up FSDA AI agent context bundles...',
    );

    try {
      await _agentService.synchronize(
        workspace: workspace,
        onProgress: (msg) => progress.update(msg),
      );

      progress.update('Generating report...');
      final reportBuffer = reportService.generateReport(
        operationLabel: 'AI Agent Setup Summary',
      );

      progress.complete(
        'FSDA AI agent context successfully installed (AGENTS.md, .fsda/architecture/, .fsda/cli/)!',
      );

      logger.log(reportBuffer.toString());

      return successCode;
    } catch (e) {
      progress.fail('Failed to setup FSDA AI agent context: $e');
      return errorSystem;
    }
  }
}
