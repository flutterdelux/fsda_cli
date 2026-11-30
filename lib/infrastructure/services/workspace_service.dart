import 'package:path/path.dart' as p;

import '../../core/constants/cli_info.dart';
import '../../core/extensions/workspace_param_x.dart';
import '../../domain/params/workspace_param.dart';
import '../bundles/package_bundle.dart';
import '../templates/config_template.dart';
import 'helpers/directory_service.dart';
import 'helpers/file_service.dart';
import 'helpers/operation_report_service.dart';

class WorkspaceService {
  final OperationReportService _reportService;
  final DirectoryService _directoryService;
  final FileService _fileService;

  const WorkspaceService({
    required OperationReportService reportService,
    required DirectoryService directoryService,
    required FileService fileService,
  }) : _reportService = reportService,
       _directoryService = directoryService,
       _fileService = fileService;

  Future<void> generate({
    required WorkspaceParam workspace,
    required Function(String) onProgress,
  }) async {
    onProgress('Creating directory structures...');
    await _createDirectoryStructure(workspace);

    onProgress('Generating ${workspace.relativeConfigPath} configuration...');
    await _createConfigYaml(workspace);

    onProgress('Creating run file...');
    await _createRunFile(workspace);

    onProgress('Updating root .gitignore...');
    await _updateGitignore(workspace.workspacePath);
  }

  Future<void> _createDirectoryStructure(WorkspaceParam workspace) async {
    final fsdaDir = p.join(workspace.workspacePath, CliInfo.fsdaDirName);
    final dirToCreate = [
      fsdaDir,
      p.join(fsdaDir, CliInfo.plansDirName),
      p.join(workspace.workspacePath, 'apps'),
      p.join(workspace.workspacePath, 'modules'),
      p.join(workspace.workspacePath, 'packages'),
    ];
    for (final path in dirToCreate) {
      await _directoryService.create(path);
      _reportService.addCreated(path);
    }
  }

  Future<void> _createConfigYaml(WorkspaceParam workspace) async {
    final path = workspace.configPath;
    final packages = packageBundle.keys.toList();

    final content = ConfigTemplate.buildConfig(
      workspaceName: workspace.workspaceName,
      packages: packages,
    );

    await _fileService.writeAsString(path: path, content: content);
    _reportService.addCreated(path);
  }

  Future<void> _createRunFile(WorkspaceParam workspace) async {
    final path = workspace.runPath;

    final content = ConfigTemplate.buildRun(workspace);

    await _fileService.writeAsString(path: path, content: content);
    _reportService.addCreated(path);
  }

  Future<void> _updateGitignore(String rootPath) async {
    final gitignorePath = p.join(rootPath, '.gitignore');
    const entriesToIgnore = ['.fsda/run.sh'];

    if (!await _fileService.exists(gitignorePath)) {
      final initialContent = [
        '# FSDA Config',
        ...entriesToIgnore,
        '',
      ].join('\n');
      await _fileService.writeAsString(
        path: gitignorePath,
        content: initialContent,
      );
      _reportService.addCreated(gitignorePath);
      return;
    }

    final currentContent = await _fileService.readAsString(gitignorePath);
    final existingLines = currentContent
        .split('\n')
        .map((line) => line.trim())
        .toSet();

    final missingEntries = entriesToIgnore
        .where((entry) => !existingLines.contains(entry))
        .toList();

    if (missingEntries.isEmpty) return;

    final buffer = StringBuffer(currentContent);
    if (!currentContent.endsWith('\n')) {
      buffer.writeln();
    }
    buffer.writeln('\n# FSDA Config');
    for (final entry in missingEntries) {
      buffer.writeln(entry);
    }

    await _fileService.writeAsString(
      path: gitignorePath,
      content: buffer.toString(),
    );
    _reportService.addInjected(gitignorePath);
  }
}
