import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fsda_cli/domain/params/workspace_param.dart';
import 'package:fsda_cli/infrastructure/services/agent_service.dart';
import 'package:fsda_cli/infrastructure/services/helpers/directory_service.dart';
import 'package:fsda_cli/infrastructure/services/helpers/file_service.dart';
import 'package:fsda_cli/infrastructure/services/helpers/operation_report_service.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

class MockOperationReportService extends Mock
    implements OperationReportService {}

class MockDirectoryService extends Mock implements DirectoryService {}

class MockFileService extends Mock implements FileService {}

class MockZipDecoder extends Mock implements ZipDecoder {}

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockOperationReportService mockReportService;
  late MockDirectoryService mockDirectoryService;
  late MockFileService mockFileService;
  late MockZipDecoder mockZipDecoder;
  late MockHttpClient mockHttpClient;
  late AgentService agentService;

  const workspacePath = '/projects/my_workspace';
  const sampleWorkspace = WorkspaceParam(
    workspaceName: 'my_workspace',
    workspacePath: workspacePath,
  );

  final archUrl = Uri.parse(
    'https://github.com/flutterdelux/fsda/releases/download/agent-bundle-latest/fsda-agent-bundle.zip',
  );
  final cliDocUrl = Uri.parse(
    'https://github.com/flutterdelux/fsda_cli/releases/download/cli-doc-bundle-latest/fsda-cli-doc-bundle.zip',
  );

  final archBytes = Uint8List.fromList('arch'.codeUnits);
  final cliDocBytes = Uint8List.fromList('cli'.codeUnits);

  final archDir = p.join(workspacePath, '.fsda', 'architecture');
  final cliDir = p.join(workspacePath, '.fsda', 'cli');
  final gitignorePath = p.join(workspacePath, '.gitignore');

  setUpAll(() {
    registerFallbackValue(Uri.parse('https://example.com'));
  });

  setUp(() {
    mockReportService = MockOperationReportService();
    mockDirectoryService = MockDirectoryService();
    mockFileService = MockFileService();
    mockZipDecoder = MockZipDecoder();
    mockHttpClient = MockHttpClient();

    agentService = AgentService(
      reportService: mockReportService,
      directoryService: mockDirectoryService,
      fileService: mockFileService,
      zipDecoder: mockZipDecoder,
      client: mockHttpClient,
    );

    when(() => mockDirectoryService.delete(any())).thenAnswer((_) async {});
    when(
      () => mockFileService.writeAsBytes(
        path: any(named: 'path'),
        bytes: any(named: 'bytes'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => mockFileService.writeAsString(
        path: any(named: 'path'),
        content: any(named: 'content'),
      ),
    ).thenAnswer((_) async {});
  });

  group('AgentService.synchronize', () {
    test(
      'GIVEN valid HTTP responses, archives with directory/traversal/new/existing entries, and missing .gitignore '
      'WHEN synchronize is called '
      'THEN downloads bundles, cleans existing target dirs, safely extracts files, creates .gitignore, and reports progress',
      () async {
        // Given
        final progressLogs = <String>[];

        when(
          () => mockHttpClient.get(archUrl),
        ).thenAnswer((_) async => http.Response.bytes(archBytes, 200));
        when(
          () => mockHttpClient.get(cliDocUrl),
        ).thenAnswer((_) async => http.Response.bytes(cliDocBytes, 200));

        // Existing target directories exist and should be cleaned
        when(
          () => mockDirectoryService.exists(archDir),
        ).thenAnswer((_) async => true);
        when(
          () => mockDirectoryService.exists(cliDir),
        ).thenAnswer((_) async => true);

        // Archive 1: includes a directory entry, a Zip Slip traversal entry, and a new file (AGENTS.md)
        final archArchive = Archive()
          ..addFile(ArchiveFile.directory('.fsda/architecture/'))
          ..addFile(ArchiveFile('../outside_evil.txt', 3, [1, 2, 3]))
          ..addFile(ArchiveFile('/abs_evil.txt', 3, [1, 2, 3]))
          ..addFile(ArchiveFile('AGENTS.md', 4, [10, 20, 30, 40]));

        // Archive 2: includes an already-existing file (.fsda/cli/ref.md)
        final cliArchive = Archive()
          ..addFile(ArchiveFile('.fsda/cli/ref.md', 2, [50, 60]));

        when(
          () => mockZipDecoder.decodeBytes(archBytes),
        ).thenReturn(archArchive);
        when(
          () => mockZipDecoder.decodeBytes(cliDocBytes),
        ).thenReturn(cliArchive);

        final agentsMdPath = p.join(workspacePath, 'AGENTS.md');
        final cliRefPath = p.join(workspacePath, '.fsda', 'cli', 'ref.md');

        when(
          () => mockFileService.exists(agentsMdPath),
        ).thenAnswer((_) async => false);
        when(
          () => mockFileService.exists(cliRefPath),
        ).thenAnswer((_) async => true);
        when(
          () => mockFileService.exists(gitignorePath),
        ).thenAnswer((_) async => false);

        // When
        await agentService.synchronize(
          workspace: sampleWorkspace,
          onProgress: progressLogs.add,
        );

        // Then
        expect(progressLogs, [
          'Downloading FSDA architecture agent bundle...',
          'Downloading FSDA CLI documentation bundle...',
          'Cleaning previous agent documentation directories...',
          'Extracting architecture bundle & AGENTS.md...',
          'Extracting CLI reference bundle...',
          'Updating root .gitignore...',
        ]);

        // Verify cleanup
        verify(() => mockDirectoryService.delete(archDir)).called(1);
        verify(() => mockDirectoryService.delete(cliDir)).called(1);
        // Verify safe extraction & report tracking (new vs existing)
        verify(
          () => mockFileService.writeAsBytes(
            path: agentsMdPath,
            bytes: Uint8List.fromList([10, 20, 30, 40]),
          ),
        ).called(1);
        verify(() => mockReportService.addCreated(agentsMdPath)).called(1);

        verify(
          () => mockFileService.writeAsBytes(
            path: cliRefPath,
            bytes: Uint8List.fromList([50, 60]),
          ),
        ).called(1);
        verify(() => mockReportService.addInjected(cliRefPath)).called(1);

        // Verify traversal paths were never written
        verifyNever(
          () => mockFileService.writeAsBytes(
            path: any(named: 'path', that: contains('evil')),
            bytes: any(named: 'bytes'),
          ),
        );

        // Verify .gitignore creation
        verify(
          () => mockFileService.writeAsString(
            path: gitignorePath,
            content:
                '# FSDA AI Agent context bundles\n.fsda/architecture/\n.fsda/cli/\n',
          ),
        ).called(1);
        verify(() => mockReportService.addCreated(gitignorePath)).called(1);
      },
    );

    test(
      'GIVEN .gitignore already exists without trailing newline and only partially contains ignored entries '
      'WHEN synchronize is called '
      'THEN appends only missing entries with a leading newline and records injected report',
      () async {
        // Given
        when(
          () => mockHttpClient.get(archUrl),
        ).thenAnswer((_) async => http.Response.bytes(archBytes, 200));
        when(
          () => mockHttpClient.get(cliDocUrl),
        ).thenAnswer((_) async => http.Response.bytes(cliDocBytes, 200));
        when(
          () => mockDirectoryService.exists(any()),
        ).thenAnswer((_) async => false);
        when(() => mockZipDecoder.decodeBytes(any())).thenReturn(Archive());

        when(
          () => mockFileService.exists(gitignorePath),
        ).thenAnswer((_) async => true);
        when(
          () => mockFileService.readAsString(gitignorePath),
        ).thenAnswer((_) async => '.dart_tool/\n.fsda/architecture/');

        // When
        await agentService.synchronize(
          workspace: sampleWorkspace,
          onProgress: (_) {},
        );

        // Then
        verify(
          () => mockFileService.writeAsString(
            path: gitignorePath,
            content:
                '.dart_tool/\n.fsda/architecture/\n\n# FSDA AI Agent context bundles\n.fsda/cli/\n',
          ),
        ).called(1);
        verify(() => mockReportService.addInjected(gitignorePath)).called(1);
      },
    );

    test(
      'GIVEN .gitignore already contains all required FSDA ignore entries '
      'WHEN synchronize is called '
      'THEN skips modifying .gitignore and does not report injection',
      () async {
        // Given
        when(
          () => mockHttpClient.get(archUrl),
        ).thenAnswer((_) async => http.Response.bytes(archBytes, 200));
        when(
          () => mockHttpClient.get(cliDocUrl),
        ).thenAnswer((_) async => http.Response.bytes(cliDocBytes, 200));
        when(
          () => mockDirectoryService.exists(any()),
        ).thenAnswer((_) async => false);
        when(() => mockZipDecoder.decodeBytes(any())).thenReturn(Archive());

        when(
          () => mockFileService.exists(gitignorePath),
        ).thenAnswer((_) async => true);
        when(
          () => mockFileService.readAsString(gitignorePath),
        ).thenAnswer((_) async => '.fsda/architecture/\n.fsda/cli/\n');

        // When
        await agentService.synchronize(
          workspace: sampleWorkspace,
          onProgress: (_) {},
        );

        // Then
        verifyNever(
          () => mockFileService.writeAsString(
            path: gitignorePath,
            content: any(named: 'content'),
          ),
        );
        verifyNever(() => mockReportService.addInjected(gitignorePath));
      },
    );

    test('GIVEN HTTP download returns non-200 status code '
        'WHEN synchronize is called '
        'THEN throws an Exception with HTTP status details', () async {
      // Given
      when(
        () => mockHttpClient.get(archUrl),
      ).thenAnswer((_) async => http.Response('Not Found', 404));

      // When & Then
      expect(
        () => agentService.synchronize(
          workspace: sampleWorkspace,
          onProgress: (_) {},
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            allOf([
              contains('Failed to download bundle from'),
              contains('(HTTP 404).'),
            ]),
          ),
        ),
      );
    });
  });
}
