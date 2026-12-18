/*
 * Copyright 2022 Copenhagen Center for Health Technology (CACHET) at the
 * Technical University of Denmark (DTU).
 * Use of this source code is governed by a MIT-style license that can be
 * found in the LICENSE file.
 */

part of '../../deployment.dart';

/// Everything a single primary device needs to run its part of a study.
///
/// Created by a [StudyDeployment] (via [DeploymentService.getDeviceDeploymentFor])
/// from the [StudyProtocol]. It holds the device's own configuration and
/// registration, its connected devices, and the tasks, triggers and task
/// controls it must run. A client stores it in [Study.deployment] and runs it.
///
/// Key points:
///  * Built by [StudyDeployment.getDeviceDeploymentFor]: holds the tasks of the
///    primary device and of all devices connected to it in the protocol.
///  * [expectedDataStreams] is computed from the task controls on first access.
///  * Call [hasBeenUpdated] after changing it. This calls [onUpdated], which
///    the [Study] holding this deployment sets.
///
/// CARP Mobile Sensing extends it as `SmartphoneDeployment`.
@JsonSerializable(includeIfNull: false, explicitToJson: true)
class PrimaryDeviceDeployment {
  /// Called by [hasBeenUpdated]. Set by the [Study] holding this deployment.
  // ponytail: one callback, since a deployment has one study. Make it a stream if more need it.
  @JsonKey(includeFromJson: false, includeToJson: false)
  void Function()? onUpdated;

  /// The configuration for the primary device this deployment is intended for.
  PrimaryDeviceConfiguration deviceConfiguration;

  /// Registration for this primary device.
  DeviceRegistration registration;

  /// The devices this device needs to connect to.
  Set<DeviceConfiguration> connectedDevices;

  /// Preregistration of connected devices, including information such as
  /// connection properties, stored per role name.
  Map<String, DeviceRegistration?> connectedDeviceRegistrations;

  /// All tasks which should be able to be executed on this or connected devices.
  Set<TaskConfiguration> tasks;

  /// All triggers originating from this device and connected devices, stored
  /// per assigned id unique within the study protocol.
  Map<String, TriggerConfiguration> triggers;

  /// The specification of tasks triggered and the devices they are sent to.
  Set<TaskControl> taskControls;

  /// Expected data about participants in the deployment to be input by users.
  Set<ExpectedParticipantData> expectedParticipantData;

  /// Application-specific data to be stored as part of a study deployment.
  ///
  /// This can be used by infrastructures or concrete applications which require
  /// exchanging additional data between the protocols and clients subsystems,
  /// outside of scope or not yet supported by CARP core.
  Map<String, dynamic>? applicationData;

  Set<ExpectedDataStream>? _expectedDataStreams;

  /// The set of expected data streams from this device deployment.
  ///
  /// Computed once from [taskControls] and cached.
  Set<ExpectedDataStream> get expectedDataStreams {
    if (_expectedDataStreams == null) {
      _expectedDataStreams = {};

      for (var control in taskControls) {
        control.task ??= getTaskByName(control.taskName);
        for (var type in control.task!.getAllExpectedDataTypes()) {
          _expectedDataStreams!.add(
            ExpectedDataStream(dataType: type, deviceRoleName: control.destinationDeviceRoleName!),
          );
        }
      }
    }

    return _expectedDataStreams!;
  }

  PrimaryDeviceDeployment({
    required this.deviceConfiguration,
    required this.registration,
    this.connectedDevices = const {},
    this.connectedDeviceRegistrations = const {},
    this.tasks = const {},
    this.triggers = const {},
    this.taskControls = const {},
    this.expectedParticipantData = const {},
  });

  // internal map, mapping task name to the task
  Map<String, TaskConfiguration>? _taskMap;

  /// Removes task measures that [server], this deployment as the server has
  /// it, does not have. Kept measures keep their sampling state.
  ///
  /// A deployment stored by an older client may hold measures the server never
  /// configured, so the server rejects its uploads (carp_study_app#762).
  void removeMeasuresNotIn(PrimaryDeviceDeployment server) {
    for (var task in tasks) {
      final types = server.getTaskByName(task.name)?.measures?.map((measure) => measure.type).toSet();
      if (types != null) task.measures?.removeWhere((measure) => !types.contains(measure.type));
    }
    _expectedDataStreams = null;
  }

  /// Get the task based on its task name in this deployment; null if not found.
  TaskConfiguration? getTaskByName(String name) {
    if (_taskMap == null) {
      _taskMap = {};
      for (var task in tasks) {
        _taskMap![task.name] = task;
      }
    }
    return _taskMap![name];
  }

  /// The time when this device deployment was last updated.
  /// This corresponds to the most recent device registration as part of this
  /// device deployment.
  DateTime get lastUpdatedOn {
    var latestUpdate = registration.registrationCreatedOn;

    for (var registration in connectedDeviceRegistrations.values) {
      if (registration != null && registration.registrationCreatedOn.isAfter(latestUpdate)) {
        latestUpdate = registration.registrationCreatedOn;
      }
    }

    return latestUpdate;
  }

  /// Tell the [Study] holding this deployment that it has been updated.
  void hasBeenUpdated() => onUpdated?.call();

  factory PrimaryDeviceDeployment.fromJson(Map<String, dynamic> json) => _$PrimaryDeviceDeploymentFromJson(json);
  Map<String, dynamic> toJson() => _$PrimaryDeviceDeploymentToJson(this);

  @override
  String toString() => '$runtimeType - device: ${deviceConfiguration.roleName}';
}

/// The status of one device in a study deployment.
///
/// Part of [StudyDeploymentStatus.deviceStatusList]. Tells whether the device
/// is registered or deployed, and which other devices must be registered first.
///
/// See [DeviceDeploymentStatus.kt](https://github.com/carp-dk/carp.core-kotlin/blob/develop/carp.deployment.core/src/commonMain/kotlin/dk/cachet/carp/deployment/domain/DeviceDeploymentStatus.kt).
@JsonSerializable(includeIfNull: false, explicitToJson: true)
class DeviceDeploymentStatus extends Serializable {
  /// The description of the device.
  DeviceConfiguration device;

  /// Determines whether the device can be deployed by retrieving a [PrimaryDeviceDeployment].
  ///
  /// Only primary devices can be deployed. However, not all primary devices
  /// necessarily need deployment; chained primary devices do not.
  ///
  /// Is null if already deployed, i.e., [status] is [DeviceDeploymentStatusTypes.Deployed].
  bool? canBeDeployed;

  /// Determines whether the device requires a device deployment, and if so,
  /// whether the deployment configuration (to initialize the device environment)
  /// can be obtained.
  /// This requires the specified device and all other primary devices it depends
  /// on to be registered.
  bool get canObtainDeviceDeployment =>
      (status == DeviceDeploymentStatusTypes.Deployed ||
      (status != DeviceDeploymentStatusTypes.Deployed &&
          (remainingDevicesToRegisterToObtainDeployment?.isEmpty ?? true)));

  /// Determines whether the device and all dependent devices have been
  /// registered successfully and is ready for deployment.
  bool get isReadyForDeployment =>
      (canBeDeployed ?? true) && (remainingDevicesToRegisterBeforeDeployment?.isEmpty ?? true);

  /// The role names of devices which need to be registered before the deployment
  /// information for this device can be obtained.
  List<String>? remainingDevicesToRegisterToObtainDeployment;

  /// The role names of devices which need to be registered before this device
  /// can be declared as successfully deployed.
  List<String>? remainingDevicesToRegisterBeforeDeployment;

  /// Get the status of this device deployment:
  /// * Unregistered
  /// * Registered
  /// * Deployed
  /// * NeedsRedeployment
  @JsonKey(includeFromJson: false, includeToJson: false)
  DeviceDeploymentStatusTypes status = DeviceDeploymentStatusTypes.Unregistered;

  DeviceDeploymentStatus({required this.device}) : super() {
    status = DeviceDeploymentStatusTypes.Unregistered;
  }

  @override
  Function get fromJsonFunction => _$DeviceDeploymentStatusFromJson;

  factory DeviceDeploymentStatus.fromJson(Map<String, dynamic> json) {
    DeviceDeploymentStatus status = FromJsonFactory().fromJson<DeviceDeploymentStatus>(json);

    // when this object was create from json deserialization,
    // the last part of the $type reflects the status
    status.status = switch (status.$type?.split('.').last) {
      'Unregistered' => DeviceDeploymentStatusTypes.Unregistered,
      'Registered' => DeviceDeploymentStatusTypes.Registered,
      'NeedsRedeployment' => DeviceDeploymentStatusTypes.NeedsRedeployment,
      'Deployed' => DeviceDeploymentStatusTypes.Deployed,
      _ => DeviceDeploymentStatusTypes.Deployed,
    };

    return status;
  }

  @override
  Map<String, dynamic> toJson() => _$DeviceDeploymentStatusToJson(this);
  @override
  String get jsonType => 'dk.cachet.carp.deployment.domain.$runtimeType';

  @override
  String toString() => '$runtimeType - device: $device, status: $status';
}

/// The types of device deployment status.
///
/// This is based on the [state diagram for a DeviceDeploymentStatus](https://github.com/carp-dk/carp.core-kotlin/blob/develop/docs/carp-deployments.md#study-and-device-deployment-state).
/// Note, however, that the `NotDeployed` state is not explicitly represented here,
/// since it is merely an abstract state in the Kotlin implementation.
enum DeviceDeploymentStatusTypes {
  /// Device deployment status for when a device has not been registered.
  Unregistered,

  /// Device deployment status for when a device has been registered.
  Registered,

  /// Device deployment status when the device has retrieved its
  /// [PrimaryDeviceDeployment] and was able to start executing the study.
  Deployed,

  /// Device deployment status when the device has previously been deployed
  /// correctly, but due to changes in device registrations needs to be redeployed.
  NeedsRedeployment,
}

/// Primary [device] and its current [registration] assigned to participants as
/// part of a participant group.
///
/// Listed in [ActiveParticipationInvitation.assignedDevices].
@JsonSerializable(includeIfNull: false, explicitToJson: true)
class AssignedPrimaryDevice {
  /// The primary device the participant is invited to use.
  PrimaryDeviceConfiguration device;

  /// The current registration of [device]; null if not registered yet.
  DeviceRegistration? registration;

  AssignedPrimaryDevice({required this.device, this.registration}) : super();

  factory AssignedPrimaryDevice.fromJson(Map<String, dynamic> json) => _$AssignedPrimaryDeviceFromJson(json);
  Map<String, dynamic> toJson() => _$AssignedPrimaryDeviceToJson(this);
}
