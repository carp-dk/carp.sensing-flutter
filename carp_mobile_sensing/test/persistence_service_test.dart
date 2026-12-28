import 'dart:convert';
import 'dart:io';

import 'package:carp_mobile_sensing/carp_mobile_sensing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory directory;
  final persistence = PersistenceService();

  setUp(() async {
    CarpMobileSensing.ensureInitialized();
    // A folder of its own, since test files run in parallel.
    directory = await Directory.systemTemp.createTemp('carp_persistence_test');
    await databaseFactory.setDatabasesPath(directory.path);
    await persistence.init();
  });

  tearDown(() async {
    await persistence.close();
    await directory.delete(recursive: true);
  });

  test('removeStudy() removes only the user tasks of that study', () async {
    final study = SmartphoneStudy(studyDeploymentId: 'deployment-1', deviceRoleName: 'phone');
    final otherDeployment = SmartphoneStudy(studyDeploymentId: 'deployment-2', deviceRoleName: 'phone');
    final otherDevice = SmartphoneStudy(studyDeploymentId: 'deployment-1', deviceRoleName: 'tablet');

    final db = await openDatabase(persistence.databaseName);
    for (final s in [study, otherDeployment, otherDevice]) {
      await persistence.saveStudy(s);
      final snapshot = UserTaskSnapshot(
        '${s.studyDeploymentId}-${s.deviceRoleName}',
        AppTask(type: 'survey', name: 'Task #1'),
        UserTaskState.enqueued,
        DateTime.now(),
        DateTime.now(),
        null,
        false,
        s.studyDeploymentId,
        s.deviceRoleName,
      );
      await db.insert(PersistenceService.TASK_QUEUE_TABLE_NAME, {
        PersistenceService.TASK_ID_COLUMN: snapshot.id,
        PersistenceService.STUDY_DEPLOYMENT_ID_COLUMN: snapshot.studyDeploymentId,
        PersistenceService.DEVICE_ROLE_NAME_COLUMN: snapshot.deviceRoleName,
        PersistenceService.TASK_COLUMN: jsonEncode(snapshot),
      });
    }

    await persistence.removeStudy(study);

    expect(await persistence.getStudy(study.studyDeploymentId, study.deviceRoleName), isNull);
    expect((await persistence.getUserTasks()).map((task) => task.id), ['deployment-2-phone', 'deployment-1-tablet']);
  });
}
