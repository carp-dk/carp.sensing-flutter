import 'package:carp_core/carp_core.dart';
import 'package:test/test.dart';

void main() {
  test('a restored deployment is listened to', () async {
    final deployment = PrimaryDeviceDeployment(
      deviceConfiguration: Smartphone(roleName: 'phone'),
      registration: DeviceRegistration(),
    );

    final study = Study<PrimaryDeviceDeployment>(
      'deployment-id',
      'phone',
      null,
      StudyDeploymentStatus(studyDeploymentId: 'deployment-id'),
      deployment,
    );

    final events = <StudyStatusEvent>[];
    study.events.listen(events.add);

    study.deviceDeploymentReceived();

    deployment.hasBeenUpdated();
    await Future.delayed(Duration.zero);

    expect(
      events.map((event) => event.event),
      contains(StudyStatusEventTypes.DeploymentUpdated),
      reason: 'updating the deployment should be reported, so it gets saved',
    );
  });

  test('a deployment is reported once per update', () async {
    final deployment = PrimaryDeviceDeployment(
      deviceConfiguration: Smartphone(roleName: 'phone'),
      registration: DeviceRegistration(),
    );

    final study = Study<PrimaryDeviceDeployment>(
      'deployment-id',
      'phone',
      null,
      StudyDeploymentStatus(studyDeploymentId: 'deployment-id'),
    );

    final events = <StudyStatusEvent>[];
    study.events.listen(events.add);

    study.deviceDeploymentReceived(deployment);
    study.deviceDeploymentReceived();

    deployment.hasBeenUpdated();
    await Future.delayed(Duration.zero);

    expect(
      events.where((event) => event.event == StudyStatusEventTypes.DeploymentUpdated).length,
      1,
      reason: 'a measurement should not be saved once per received deployment',
    );
  });

  // carp_study_app#762: older clients stored measures the server never configured.
  test('a stored deployment drops measures the server copy does not have', () {
    PrimaryDeviceDeployment deployment(List<String> types, [String role = 'phone']) {
      final task = BackgroundTask(
        name: 'task',
        measures: types.map((type) => Measure(type: type)).toList(),
      );
      return PrimaryDeviceDeployment(
        deviceConfiguration: Smartphone(roleName: role),
        registration: DeviceRegistration(),
        tasks: {task},
        taskControls: {
          TaskControl(
            triggerId: 0,
            task: task,
            targetDevice: Smartphone(roleName: 'phone'),
          ),
        },
      );
    }

    final stored = deployment(['a', 'a.injected']);
    final study = Study<PrimaryDeviceDeployment>(
      'deployment-id',
      'phone',
      null,
      StudyDeploymentStatus(studyDeploymentId: 'deployment-id'),
      stored,
    );
    final kept = stored.tasks.single.measures!.first;

    study.deviceDeploymentReceived(deployment(['a'], 'watch'));
    expect(stored.expectedDataStreams.map((s) => s.dataType), contains('a.injected'), reason: 'wrong role');

    study.deviceDeploymentReceived(deployment(['a']));

    expect(study.deployment, same(stored));
    expect(stored.tasks.single.measures!.single, same(kept), reason: 'keeps its sampling state');
    expect(stored.expectedDataStreams.map((s) => s.dataType).toSet(), {'a', CarpDataTypes.COMPLETED_TASK});
  });
}
