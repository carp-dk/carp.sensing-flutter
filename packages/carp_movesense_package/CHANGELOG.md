## 4.1.1

* fix: `MovesenseDeviceManager.createRegistration` did not set `MovesenseDeviceRegistration.serial`. It is now the serial number of the connected device. (#650)

## 4.1.0

* upgrade to `carp_core` ^3.0.0 and `carp_mobile_sensing` ^3.0.0
* register `MovesenseDeviceRegistration` for JSON, so a deployment holding a Movesense registration can be read again (#561)

## 4.0.0

* requires `movesense_plus` ^2.0.2, which reports a sensor iOS already reconnected after an app relaunch as connected
* **BREAKING (dependency only)**: migrated from the discontinued [`carp_movesense_flutter`](https://pub.dev/packages/carp_movesense_flutter) plugin to [`movesense_plus`](https://pub.dev/packages/movesense_plus) 2.x, using its typed `MovesenseDevice` API (connection status, device info, battery, subscriptions) instead of the `Mds` compatibility facade
* `MovesenseDeviceManager.serial` and `deviceInfo` are now read-only and come from the connected `movesense_plus` device (exposed as `device`); `serial` is cleared on disconnect
* the battery level is no longer faked as 80% before the first read, and the battery polling timer is cancelled on disconnect
* fix IMU gyroscope and magnetometer samples being read from the accelerometer array
* fix HR parsing crashing when a notification has no R-R intervals
* the state probe no longer skips the first 10 tap events
* removed the unused `MovesenseMultiStateChangeProbe` and `MovesenseState` enum (use `movesense_plus` `MovesenseDevice.getStateEvents` directly)

## 3.1.0

* require `carp_serializable` ^3.0.0, which replaces the built-in `Uuid` with the [uuid](https://pub.dev/packages/uuid) package

## 3.0.1

* default `namePrefix` to `'Movesense'` (mirroring `PolarDevice`), so BLE scan filtering works for Movesense devices deployed from CAWS without an explicit prefix

## 3.0.0

* **BREAKING (dependency only)**: migrated from the [`mdsflutter`](https://pub.dev/packages/mdsflutter) plugin to the [`carp_movesense_flutter`](https://pub.dev/packages/carp_movesense_flutter) plugin.
* The **public Dart API of this sampling package is unchanged**
* `carp_movesense_flutter` **bundles the native Movesense MDS libraries** (the Android `mdslib` `.aar` and the iOS `MovesenseMDS.xcframework`). Apps that upgrade should **remove the now-obsolete manual Movesense SDK setup**: the manually vendored `android/libs/mdslib-*.aar` + `flatDir` repository, and the `pod 'Movesense', :git => ...` line in the iOS `Podfile`. See the README for details.
* Raised the minimum Dart SDK to `3.12.2` (required by `carp_movesense_flutter`).

## 2.0.2

* disconnect from MDS when a connection attempt fails, so the native SDK stops auto-retrying in the background and the device settles as disconnected

## 2.0.1

* register the 1.x `MovesenseDevice` device type as a `fromJson` alias, for backwards compatibility with studies created on CAMS 1.x (protocol API level < 2.0)

## 2.0.0

* upgrade to CARP Core and CAMS API level 2.0.0

## 1.7.6

* fix of [#451](https://github.com/cph-cachet/carp.sensing-flutter/issues/451)

## 1.7.5

* fix of [#378](https://github.com/cph-cachet/carp_studies_app/issues/378)
* upgrade to latest Flutter plugins

## 1.7.3

* fix of [#455](https://github.com/cph-cachet/carp.sensing-flutter/issues/455)

## 1.7.2

* added device information measure and probe to get the device information from connected Movesense devices
* better error handling and messages
* fix of [#448](https://github.com/cph-cachet/carp.sensing-flutter/issues/448)
* fix of error on reconnect

## 1.6.0

* upgrade to carp_serialization v. 2.0 & carp_mobile_sensing: 1.10.0

## 1.5.1

* fix compatibility with Flutter 3.24

## 1.5.0

* upgrading to carp_mobile_sensing v. 1.9.0 (better permission handling)

## 1.4.5

* upgrade of plugin versions
* cleanup in pubspec

## 1.4.2

* added unit tests
* improved documentation

## 1.4.1

* initial release supporting Movesense device management and sampling of tap events, HR, ECG, temperature, and IMU measures.
* updated docs
