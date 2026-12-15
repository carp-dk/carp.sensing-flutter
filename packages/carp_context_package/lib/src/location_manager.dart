/*
 * Copyright 2018 the Technical University of Denmark (DTU).
 * Use of this source code is governed by a MIT-style license that can be
 * found in the LICENSE file.
 */
part of '../carp_context_package.dart';

/// The precision of the location. A lower precision gives longer battery life.
///
/// Set on [LocationService.accuracy].
///
/// This is modelled following [LocationAccuracy](https://pub.dev/documentation/location_platform_interface/latest/location_platform_interface/LocationAccuracy.html)
/// in the location plugin. This is good compromise between the iOS and Android models:
///
///  * iOS [CLLocationAccuracy](https://developer.apple.com/documentation/corelocation/cllocationaccuracy?language=objc)
///  * Android [LocationRequest](https://developers.google.com/android/reference/com/google/android/gms/location/LocationRequest)
enum GeolocationAccuracy {
  /// Location is accurate within a distance of 3000m on iOS and 500m on Android.
  powerSave,

  /// Location is accurate within a distance of 1000m on iOS and 500m on Android.
  low,

  /// Location is accurate within a distance of 100m on iOS and between 100m and
  /// 500m on Android.
  balanced,

  /// Location is accurate within a distance of 10m on iOS and between 0m and
  /// 100m on Android.
  high,

  /// Location accuracy is optimized for navigation on iOS and between 0m and
  /// 100m on Android.
  navigation,

  /// Location accuracy is reduced for iOS 14+ devices, matches the
  /// [GeolocationAccuracy.powerSave] on iOS 13 and below and all other platforms.
  reduced,
}

/// Singleton that gives access to the phone's location, also while the app
/// is in the background.
///
/// All location-based probes in this package share it: [ConfigurableLocationProbe],
/// [GeofenceProbe], [MobilityProbe], [WeatherProbe] and [AirQualityProbe].
/// [LocationServiceManager] configures it from a [LocationService].
///
/// Key points:
///  * Call [enable] (done by [configure]) before reading location.
///  * [configure] runs only once; later calls are ignored.
///  * [getLocation] throws a [StateError] if no location can be found.
///  * Errors on the native location stream are logged and dropped.
///
/// Note that this [LocationManager] **tries** to handle location permissions
/// during its configuration (via the [configure] method) and the [hasPermission]
/// and [requestPermission] methods.
///
/// **However**, it is much better - and also recommended by both Apple and
/// Google - to handle permissions on an application level and show the location
/// permission dialogue to the user **before** using probes that depend on location.
///
/// This [LocationManager] is based on the [location](https://pub.dev/packages/location)
/// plugin.
class LocationManager {
  static final LocationManager _instance = LocationManager._();
  LocationManager._();

  /// Gets the singleton [LocationManager] instance.
  factory LocationManager() => _instance;

  bool _enabled = false, _configured = false;
  final _provider = location.Location();
  Location? _lastKnownLocation;

  /// True after [enable] has found the phone's location service turned on.
  ///
  /// Does not say whether permission is granted; use [hasPermission].
  bool get enabled => _enabled;

  /// Is the location service configured via the [configure] method.
  bool get configured => _configured;

  /// Is the location service enabled in background mode?
  Future<bool> isBackgroundModeEnabled() async => await _provider.isBackgroundModeEnabled();

  /// Does this location manager have permission to access location?
  Future<bool> hasPermission() async => (await _provider.hasPermission()) == location.PermissionStatus.granted;

  /// Request permissions to access location.
  ///
  /// Requesting access to location is a two step process on both Android and iOS:
  ///
  ///  1. First, ask for using location 'when in use'
  ///  2. Then, ask for using location 'always'
  ///
  /// See the [FAQ in the permission_handler](https://pub.dev/packages/permission_handler#requesting-permissionlocationalways-always-returns-denied-on-android-10-api-29-what-can-i-do)
  /// plugin or the [Android](https://developer.android.com/develop/sensors-and-location/location/permissions#request-only-foreground)
  /// or [iOS](https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services)
  /// documentation.
  ///
  /// Note that if the permission is [PermissionStatus.permanentlyDenied], no dialog will be
  /// shown on [requestPermission]. In this case, the Settings page from the
  /// OS needs to be shown and the user needs to manually allow access to location.
  /// The permission_handler plugin has a method named `openAppSettings()` which
  /// opens the Settings page on Android / iOS.
  /// This method is, however, **NOT** used by this context sampling package, since
  /// handling of permissions should be taken care of on an app level.
  ///
  /// Goes through [SmartPhoneClientManager.requestPermissions] so it never
  /// collides with another dialog. Asks 'when in use' first, then 'always'.
  Future<PermissionStatus> requestPermission() async {
    debug('$runtimeType - Requesting permission to access location...');

    await SmartPhoneClientManager().requestPermissions([Permission.locationWhenInUse, Permission.locationAlways]);

    final granted = await hasPermission();
    if (!granted) {
      warning(
        "$runtimeType - The user opted not to allow collection of location data. "
        "The only way to change the permission's status now is to let the "
        "user manually enables it in the system settings.",
      );
    }
    return granted ? PermissionStatus.granted : PermissionStatus.denied;
  }

  // The running enable() call, shared by concurrent callers.
  Future<void>? _enabling;

  /// Enables location access, also while the app runs in the background.
  ///
  /// Asks the user to turn on the phone's location service if it is off.
  /// Then enables 'background mode' (location while the app is not in use but
  /// still running), but only if the 'location always' permission is already
  /// granted; otherwise this step is retried on the next call.
  /// On Android, skips the plugin's own foreground service (and disables it if
  /// running) when CAMS' [BackgroundService] is already enabled, avoiding
  /// duplicate notifications.
  /// Concurrent calls share the same running future.
  /// Call [configure] afterwards to apply a [LocationService].
  Future<void> enable() => _enabling ??= _enable().whenComplete(() => _enabling = null);

  Future<void> _enable() async {
    if (!enabled) {
      info('Enabling $runtimeType...');

      bool serviceEnabled = await _provider.serviceEnabled();
      if (!serviceEnabled) {
        serviceEnabled = await _provider.requestService();
        if (!serviceEnabled) {
          warning('$runtimeType - Location service could not be enabled.');
          return;
        }
      }
      _enabled = true;
    }

    await _syncBackgroundMode();
  }

  Future<void> _syncBackgroundMode() async {
    // On Android, CAMS' BackgroundService already runs a foreground service,
    // so skip the location plugin's own one to avoid duplicate notifications.
    final usePluginFgs = !(Platform.isAndroid && BackgroundService().isEnabled);

    if (!usePluginFgs) {
      await _disableBackgroundMode();
    } else if (!await _provider.isBackgroundModeEnabled() && await Permission.locationAlways.isGranted) {
      // Retried on every call: the plugin natively pops the 'location always'
      // dialog here if not granted, outside CAMS' permission queue - so only
      // enable background mode once the permission is there.
      // Set the texts before going foreground, else the plugin default
      // notification is posted and may overwrite a later update.
      await _changeNotificationOptions();
      if (!(Platform.isAndroid && BackgroundService().isEnabled)) {
        try {
          final backgroundMode = await _provider.enableBackgroundMode();
          info('$runtimeType - Location service enabled, background mode: $backgroundMode');
        } catch (error) {
          warning('$runtimeType - Could not enable background mode - $error');
        }
      }
    }

    // Reconcile if BackgroundService toggled while awaiting above.
    if ((!(Platform.isAndroid && BackgroundService().isEnabled)) != usePluginFgs) {
      await _syncBackgroundMode();
    }
  }

  LocationService? _configuration;

  /// The [LocationService] given to [configure], or null if not configured.
  LocationService? get configuration => _configuration;

  /// Configures the [LocationManager] from a [LocationService].
  ///
  /// Calls [enable] first. On Android it also sets up the notification shown
  /// while location runs in the background, using defaults for missing
  /// notification texts, and asks for 'when in use' permission if not granted.
  /// Then applies accuracy, distance and interval on both platforms.
  /// Does nothing if already [configured]. Failures are logged, not thrown.
  Future<void> configure(LocationService configuration) async {
    // fast out if already configured
    if (configured) return;
    _configuration = configuration;

    // ensured that this location manager is enable first
    await enable();

    info('Configuring $runtimeType - configuration: $configuration');
    _configured = false;

    // Only on Android, configure the notification shown when running in background.
    if (Platform.isAndroid) {
      // Need to check if location permission has been granted before trying to
      // change settings using the "changeSettings()" methods.
      // The location plugin will throw a native Android exception trying to change
      // setting without permissions to access location. And this exception is not
      // propagated to Flutter and is hence not caught by the try-catch block below.
      //
      // See https://github.com/Lyokone/flutterlocation/blob/c14f8173caf33f8c38d01b28c94e0804c63e0db9/packages/location/android/src/main/java/com/lyokone/location/FlutterLocation.java#L201
      var permission = await Permission.location.status;
      if (permission != PermissionStatus.granted) {
        warning(
          "$runtimeType - Permission to collect location data has not been granted. "
          "Cannot configure $runtimeType. "
          "Make sure to grant this BEFORE sensing is resumed. "
          "The context sampling package does not handle location permissions. This should be handled on the application level.",
        );

        // If not granted, try to request 'when in use' permission.
        await SmartPhoneClientManager().requestPermissions([Permission.locationWhenInUse]);
      }

      await _changeNotificationOptions();
    }

    // Change location settings - both Android and iOS.
    try {
      await _provider.changeSettings(
        accuracy: location.LocationAccuracy.values[configuration.accuracy.index],
        distanceFilter: configuration.distance,
        interval: configuration.interval.inMilliseconds,
        // The plugin defaults to true on iOS, and nothing resumes updates after a pause.
        pausesLocationUpdatesAutomatically: false,
      );

      info('$runtimeType - configured successfully.');
      _configured = true;
    } catch (error) {
      warning('$runtimeType - Configuration failed - $error');
    }
  }

  Future<void> _disableBackgroundMode() async {
    try {
      if (await _provider.isBackgroundModeEnabled()) {
        await _provider.enableBackgroundMode(enable: false);
        info('$runtimeType - Disabled location background mode (CAMS BackgroundService is active).');
      }
    } catch (error) {
      warning('$runtimeType - Could not disable location background mode - $error');
    }
  }

  // Applies the notification texts of [configuration] on Android.
  Future<void> _changeNotificationOptions() async {
    if (!Platform.isAndroid) return;
    final configuration = _configuration;
    try {
      await _provider.changeNotificationOptions(
        title: configuration?.notificationTitle ?? 'CARP Location Service',
        subtitle: configuration?.notificationMessage ?? 'The location service is running in the background',
        description:
            configuration?.notificationDescription ??
            'Background location is on to keep the CARP Mobile Sensing app up-to-date with your location. '
                'This is required for main features to work properly when the app is not in use.',
        onTapBringToFront: configuration?.notificationOnTapBringToFront ?? false,
        iconName: configuration?.notificationIconName,
      );
    } catch (error) {
      warning('$runtimeType - Configuration of Android notification failed - $error\nIgnoring this.');
    }
  }

  /// The last known location, if any.
  Location? get lastKnownLocation => _lastKnownLocation;

  /// Gets the current location of the phone. In case the location cannot be
  /// obtained within 6 seconds, the [lastKnownLocation] is returned.
  ///
  /// Throws a [StateError] if there is neither a new nor a last known location
  /// (e.g. no permission to access location).
  Future<Location> getLocation() async {
    try {
      _lastKnownLocation = await onLocationChanged.first.timeout(const Duration(seconds: 6));
    } catch (_) {}

    if (_lastKnownLocation == null) {
      warning('$runtimeType - Could not get location.');
      throw StateError('Could not get location.');
    }
    return _lastKnownLocation!;
  }

  // The following implementation of getLocation() does not work, since the
  // _provider.getLocation() method sometimes never returns.
  //
  // See issue https://github.com/cph-cachet/carp.sensing-flutter/issues/389
  //
  // Future<Location> getLocation() async => _lastKnownLocation =
  //     Location.fromLocationData(await _provider.getLocation().timeout(
  //           const Duration(seconds: 6),
  //           // onTimeout: () => lastKnownLocation,
  //         ));

  /// Returns a stream of [Location] objects. Each event also updates
  /// [lastKnownLocation].
  ///
  /// The underlying native `location` plugin reports permission errors
  /// (e.g. PERMISSION_DENIED_NEVER_ASK) on its event channel. `handleError`
  /// absorbs them here so they don't propagate as unhandled future errors
  /// to downstream subscribers.
  Stream<Location> get onLocationChanged => _provider.onLocationChanged
      .handleError((Object error) {
        warning('$runtimeType - native location stream error absorbed: $error');
      })
      .map((location) => _lastKnownLocation = Location.fromLocationData(location));

  @override
  toString() => configuration != null
      ? '$runtimeType\n${configuration!.accuracy.name} | ${configuration!.distance.toInt()} m | ${configuration!.interval.inSeconds} secs'
      : '$runtimeType';
}
