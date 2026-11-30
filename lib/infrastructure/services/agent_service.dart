import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../domain/params/workspace_param.dart';
import 'helpers/directory_service.dart';
import 'helpers/file_service.dart';
import 'helpers/operation_report_service.dart';

class AgentService {
  final OperationReportService _reportService;
  final DirectoryService _directoryService;
  final FileService _fileService;
  final ZipDecoder _zipDecoder;
  final http.Client _client;

  static const _archBundleUrl =
      'https://github.com/flutterdelux/fsda/releases/download/agent-bundle-latest/fsda-agent-bundle.zip';
  static const _cliDocBundleUrl =
      'https://github.com/flutterdelux/fsda_cli/releases/download/cli-doc-bundle-latest/fsda-cli-doc-bundle.zip';

  const AgentService({
    required OperationReportService reportService,
    required DirectoryService directoryService,
    required FileService fileService,
    required ZipDecoder zipDecoder,
    required http.Client client,
  }) : _reportService = reportService,
       _directoryService = directoryService,
       _fileService = fileService,
       _zipDecoder = zipDecoder,
       _client = client;

  Future<void> synchronize({
    required WorkspaceParam workspace,
    required Function(String) onProgress,
  }) async {
    final rootPath = workspace.workspacePath;

    onProgress('Downloading FSDA architecture agent bundle...');
    final archZipBytes = await _downloadBundle(_archBundleUrl);

    onProgress('Downloading FSDA CLI documentation bundle...');
    final cliZipBytes = await _downloadBundle(_cliDocBundleUrl);

    onProgress('Cleaning previous agent documentation directories...');
    await _cleanExistingTarget(p.join(rootPath, '.fsda', 'architecture'));
    await _cleanExistingTarget(p.join(rootPath, '.fsda', 'cli'));

    onProgress('Extracting architecture bundle & AGENTS.md...');
    await _extractZipToWorkspace(zipBytes: archZipBytes, targetRoot: rootPath);

    onProgress('Extracting CLI reference bundle...');
    await _extractZipToWorkspace(zipBytes: cliZipBytes, targetRoot: rootPath);

    onProgress('Updating root .gitignore...');
    await _updateGitignore(rootPath);
  }

  // ===================== Helpers =========================

  Future<List<int>> _downloadBundle(String url) async {
    final response = await _client.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw Exception(
        'Failed to download bundle from $url (HTTP ${response.statusCode}).',
      );
    }
    return response.bodyBytes;
  }

  Future<void> _cleanExistingTarget(String dirPath) async {
    if (await _directoryService.exists(dirPath)) {
      await _directoryService.delete(dirPath);
    }
  }

  Future<void> _extractZipToWorkspace({
    required List<int> zipBytes,
    required String targetRoot,
  }) async {
    final archive = _zipDecoder.decodeBytes(zipBytes);

    for (final file in archive) {
      if (!file.isFile) continue;

      final normalizedRelPath = p.normalize(file.name);
      // Cegah path traversal (Zip Slip)
      if (p.isAbsolute(normalizedRelPath) ||
          normalizedRelPath.startsWith('..')) {
        continue;
      }

      final outPath = p.join(targetRoot, normalizedRelPath);
      final existed = await _fileService.exists(outPath);

      await _fileService.writeAsBytes(path: outPath, bytes: file.content);

      if (existed) {
        _reportService.addInjected(outPath);
      } else {
        _reportService.addCreated(outPath);
      }
    }
  }

  Future<void> _updateGitignore(String rootPath) async {
    final gitignorePath = p.join(rootPath, '.gitignore');
    const entriesToIgnore = ['.fsda/architecture/', '.fsda/cli/'];

    if (!await _fileService.exists(gitignorePath)) {
      final initialContent = [
        '# FSDA AI Agent context bundles',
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
    buffer.writeln('\n# FSDA AI Agent context bundles');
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
