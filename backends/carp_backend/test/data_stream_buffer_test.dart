import 'dart:async';

import 'package:carp_backend/carp_backend.dart';
import 'package:carp_core/carp_core.dart' hide Smartphone;
import 'package:carp_mobile_sensing/carp_mobile_sensing.dart';
import 'package:carp_serializable/carp_serializable.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

/// [CarpDataManager.onMeasurement] is a no-op - measurements are written to
/// SQLite by the [DataStreamBuffer]'s own subscription. So a replaced manager
/// must detach from the buffer, or it keeps writing. The buffer is a singleton
/// backed by one app-wide `carp-data.db`, so it must be detached from, never
/// closed. See issue #598.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() => CarpMobileSensing.ensureInitialized());

  test('detach stops buffering but keeps the database open', () async {
    final buffer = DataStreamBuffer();
    final deployment = SmartphoneDeployment(
      deviceConfiguration: Smartphone(roleName: 'phone'),
      registration: DeviceRegistration(),
    );
    final measurements = StreamController<Measurement>.broadcast();
    await deleteDatabase('${await getDatabasesPath()}/${SQLiteDataManager.DATABASE_NAME}.db');

    await buffer.initialize(deployment, measurements.stream);

    measurements.add(Measurement.fromData(Error(message: 'buffered')));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await _rowCount(buffer), 1);

    await buffer.detach();

    // No further writes from the detached deployment...
    measurements.add(Measurement.fromData(Error(message: 'after detach')));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await _rowCount(buffer), 1);

    // ...but the database stays open so a replacement manager can use it,
    // and the un-uploaded row is still there.
    expect(buffer.database!.isOpen, isTrue);

    await measurements.close();
  });

  // CAWS only has the `<type>` stream. carp_study_app#762 for completedapptask.
  test('data stored as <type>.<kind> by another CAMS version is uploaded as <type>', () async {
    const health = '${NameSpace.CARP}.health';
    FromJsonFactory().register(Error(message: ''), type: health); // stands in for HealthData

    final buffer = DataStreamBuffer();
    final phone = Smartphone(roleName: 'phone');
    // the typed measure is what CAMS 2.0-2.6 added to its stored copy of the deployment
    final task = BackgroundTask(
      measures: [
        Measure(type: CamsDataTypes.COMPLETED_APP_TASK),
        Measure(type: '${CamsDataTypes.COMPLETED_APP_TASK}.${AppTask.SURVEY_TYPE}'),
        Measure(type: health),
        Measure(type: 'unreadable'),
      ],
    );
    final deployment = SmartphoneDeployment(
      deviceConfiguration: phone,
      registration: DeviceRegistration(),
      tasks: {task},
      taskControls: {TaskControl(triggerId: 0, task: task, targetDevice: phone)},
    );
    final measurements = StreamController<Measurement>.broadcast();
    await deleteDatabase('${await getDatabasesPath()}/${SQLiteDataManager.DATABASE_NAME}.db');
    await buffer.initialize(deployment, measurements.stream);

    for (final type in [AppTask.SURVEY_TYPE, AppTask.HEALTH_ASSESSMENT_TYPE]) {
      measurements.add(Measurement.fromData(CompletedAppTask(taskName: 't', taskType: type)));
    }
    // as stored by CAMS 1.x
    measurements.add(
      Measurement.fromData(
        CompletedAppTask(taskName: 't', taskType: AppTask.AUDIO_TYPE)..$type = CamsDataTypes.COMPLETED_APP_TASK,
      ),
    );
    measurements.add(Measurement.fromData(Error(message: 'has no data stream')));
    await Future<void>.delayed(const Duration(seconds: 1)); // rows are flushed every 500 ms
    // health.steps as stored by CAMS 1.x, and data with no fromJson function
    for (final type in ['$health.steps', 'unreadable']) {
      await buffer.database!.insert(SQLiteDataManager.MEASUREMENT_TABLE_NAME, {
        SQLiteDataManager.UPLOADED_COLUMN: 0,
        SQLiteDataManager.DEPLOYMENT_ID_COLUMN: deployment.studyDeploymentId,
        SQLiteDataManager.DEVICE_ROLE_NAME_COLUMN: phone.roleName,
        SQLiteDataManager.DATATYPE_COLUMN: type,
        SQLiteDataManager.MEASUREMENT_COLUMN: '{"sensorStartTime":0,"data":{"__type":"$type","message":"steps"}}',
      });
    }

    final batches = await buffer.getDataStreamBatches();
    final data = {
      for (final batch in batches) batch.dataStream.dataType: batch.measurements.map((m) => m.data.toJson()),
    };
    expect(data.keys, [CamsDataTypes.COMPLETED_APP_TASK, health]);
    expect(data.values.first.map((d) => d['__type']).toSet(), {CamsDataTypes.COMPLETED_APP_TASK});
    expect(data.values.first.map((d) => d['taskType']), [
      AppTask.SURVEY_TYPE,
      AppTask.HEALTH_ASSESSMENT_TYPE,
      AppTask.AUDIO_TYPE,
    ]);
    expect(data[health], [
      {'__type': health, 'message': 'steps'},
    ]);
    expect(await buffer.skippedDataTypes, {CarpDataTypes.ERROR});

    await buffer.detach();
    await measurements.close();
  });
}

Future<int> _rowCount(DataStreamBuffer buffer) async =>
    (await buffer.database!.query(SQLiteDataManager.MEASUREMENT_TABLE_NAME)).length;
