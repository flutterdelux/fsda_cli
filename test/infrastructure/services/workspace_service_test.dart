import 'package:fsda_cli/core/constants/cli_info.dart';
import 'package:fsda_cli/core/extensions/workspace_param_x.dart';
import 'package:fsda_cli/domain/params/workspace_param.dart';
import 'package:fsda_cli/infrastructure/bundles/package_bundle.dart';
import 'package:fsda_cli/infrastructure/services/helpers/directory_service.dart';
import 'package:fsda_cli/infrastructure/services/helpers/file_service.dart';
import 'package:fsda_cli/infrastructure/services/helpers/operation_report_service.dart';
import 'package:fsda_cli/infrastructure/services/workspace_service.dart';
import 'package:fsda_cli/infrastructure/templates/config_template.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

class MockOperationReportService extends Mock
    implements OperationReportService {}

class MockDirectoryService extends Mock implements DirectoryService {}

class MockFileService extends Mock implements FileService {}

void main() {
  late MockOperationReportService mockReportService;
  late MockDirectoryService mockDirectoryService;
  late MockFileService mockFileService;
  late WorkspaceService workspaceService;

  const workspacePath = '/projects/my_workspace';
  const sampleWorkspace = WorkspaceParam(
    workspaceName: 'my_workspace',
    workspacePath: workspacePath,
  );

  final gitignorePath = p.join(workspacePath, '.gitignore');

  setUp(() {
    mockReportService = MockOperationReportService();
    mockDirectoryService = MockDirectoryService();
    mockFileService = MockFileService();

    workspaceService = WorkspaceService(
      reportService: mockReportService,
      directoryService: mockDirectoryService,
      fileService: mockFileService,
    );

    when(() => mockDirectoryService.create(any())).thenAnswer((_) async {});
    when(
      () => mockFileService.writeAsString(
        path: any(named: 'path'),
        content: any(named: 'content'),
      ),
    ).thenAnswer((_) async {});
  });

  group('WorkspaceService.generate', () {
    test(
      'GIVEN valid WorkspaceParam and missing .gitignore '
      'WHEN generate is called '
      'THEN creates workspace directories, config.yaml, run.sh, creates .gitignore, and reports progress',
      () async {
        // Given
        final progressLogs = <String>[];
        final expectedFsdaDir = p.join(workspacePath, CliInfo.fsdaDirName);
        final expectedDirs = [
          expectedFsdaDir,
          p.join(expectedFsdaDir, CliInfo.plansDirName),
          p.join(workspacePath, 'apps'),
          p.join(workspacePath, 'modules'),
          p.join(workspacePath, 'packages'),
        ];

        when(
          () => mockFileService.exists(gitignorePath),
        ).thenAnswer((_) async => false);

        // When
        await workspaceService.generate(
          workspace: sampleWorkspace,
          onProgress: progressLogs.add,
        );

        // Then
        expect(progressLogs, [
          'Creating directory structures...',
          'Generating ${sampleWorkspace.relativeConfigPath} configuration...',
          'Creating run file...',
          'Updating root .gitignore...',
        ]);

        // 1. Verify directory creation
        for (final dirPath in expectedDirs) {
          verify(() => mockDirectoryService.create(dirPath)).called(1);
          verify(() => mockReportService.addCreated(dirPath)).called(1);
        }

        // 2. Verify config.yaml creation
        verify(
          () => mockFileService.writeAsString(
            path: sampleWorkspace.configPath,
            content: ConfigTemplate.buildConfig(
              workspaceName: 'my_workspace',
              packages: packageBundle.keys.toList(),
            ),
          ),
        ).called(1);
        verify(
          () => mockReportService.addCreated(sampleWorkspace.configPath),
        ).called(1);

        // 3. Verify run.sh creation
        verify(
          () => mockFileService.writeAsString(
            path: sampleWorkspace.runPath,
            content: ConfigTemplate.buildRun(sampleWorkspace),
          ),
        ).called(1);
        verify(
          () => mockReportService.addCreated(sampleWorkspace.runPath),
        ).called(1);

        // 4. Verify .gitignore creation
        verify(
          () => mockFileService.writeAsString(
            path: gitignorePath,
            content: '# FSDA Config\n.fsda/run.sh\n',
          ),
        ).called(1);
        verify(() => mockReportService.addCreated(gitignorePath)).called(1);
      },
    );

    test(
      'GIVEN .gitignore already exists without trailing newline and without .fsda/run.sh '
      'WHEN generate is called '
      'THEN appends .fsda/run.sh with leading newline and reports injected',
      () async {
        // Given
        when(
          () => mockFileService.exists(gitignorePath),
        ).thenAnswer((_) async => true);
        when(
          () => mockFileService.readAsString(gitignorePath),
        ).thenAnswer((_) async => '.dart_tool/\nbuild/');

        // When
        await workspaceService.generate(
          workspace: sampleWorkspace,
          onProgress: (_) {},
        );

        // Then
        verify(
          () => mockFileService.writeAsString(
            path: gitignorePath,
            content: '.dart_tool/\nbuild/\n\n# FSDA Config\n.fsda/run.sh\n',
          ),
        ).called(1);
        verify(() => mockReportService.addInjected(gitignorePath)).called(1);
      },
    );

    test(
      'GIVEN .gitignore already contains .fsda/run.sh '
      'WHEN generate is called '
      'THEN skips modifying .gitignore and does not report injection',
      () async {
        // Given
        when(
          () => mockFileService.exists(gitignorePath),
        ).thenAnswer((_) async => true);
        when(
          () => mockFileService.readAsString(gitignorePath),
        ).thenAnswer((_) async => '.dart_tool/\n.fsda/run.sh\n');

        // When
        await workspaceService.generate(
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
  });
}
