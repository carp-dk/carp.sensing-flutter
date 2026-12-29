## 2.2.1

* fix: `MovisensHRV` and `MovisensIsHrvValid` used the data type of `MovisensHR` (`hr_mean`), so transforming them to OMH or FHIR failed. They now use `hrv` and `is_hrv_valid`, and can be deserialized. (#651)

## 2.2.0

* upgrade to `carp_core` ^3.0.0 and `carp_mobile_sensing` ^3.0.0
* removed the unused `convert` dependency (#666)

## 2.1.0

* require `carp_serializable` ^3.0.0, which replaces the built-in `Uuid` with the [uuid](https://pub.dev/packages/uuid) package

## 2.0.1

* register the 1.x `MovisensDevice` device type as a `fromJson` alias, for backwards compatibility with studies created on CAMS 1.x (protocol API level < 2.0)

## 2.0.0

* upgrade to CARP Core and CAMS API level 2.0.0

## 1.6.2

* upgrade to carp_serialization v. 2.0 & carp_mobile_sensing: 1.10.0
* upgrade to latest Flutter plugins

## 1.5.0

* upgrading to carp_mobile_sensing v. 1.9.0 (better permission handling)

## 1.4.1

* upgrade of pubspec dependencies

## 1.1.0

* update to `carp_mobile_sensing` v. 1.1.0
* update to `movisens_flutter` v. 1.1.0 (now support for both iOS and Android)

## 0.40.0

* update to `carp_mobile_sensing` v. 0.40.0

## 0.33.0

* update to `carp_mobile_sensing` v. 0.33.0

## 0.31.0

* update to `carp_mobile_sensing` v. 0.31.0

## 0.30.1

* upgrade to null-safety
* update to `carp_mobile_sensing` v. 0.30.1

## 0.21.0

* update to `carp_mobile_sensing` v. 0.21.x

## 0.20.4

* update to `carp_mobile_sensing` v. 0.20.4

## 0.20.3

* update to `carp_core` v. 0.20.3 (json serialization)

## 0.20.0

* **BREAKING:** upgrade to `carp_mobile_sensing` v. 0.20.x

## 0.12.0

* upgrade to `carp_mobile_sensing` v. 0.12.x

## 0.11.0

* upgrade to `carp_mobile_sensing` v. 0.11.x

## 0.9.6

* fix: implementing common sampling schema
* doc: misc missing documentation

## 0.9.5

* upgrade to `carp_mobile_sensing` v. 0.9.5

## 0.9.3

* upgrade to `carp_mobile_sensing` v. 0.9.3

## 0.9.2

* upgrade to `carp_mobile_sensing` v. 0.9.2

## 0.9.0

* upgrade to `carp_mobile_sensing` v. 0.9.x

## 0.1.9

* upgrade to `carp_mobile_sensing` v. 0.7.x

## 0.1.8

* documentation improvements
* added example

## 0.1.7

* allignment with `carp_mobile_sensing` v. 0.6.1.

## 0.1.6

* support for Open mHealth data formats for `HeartRate` and `StepCount`
* improvement to documentation

## 0.1.5

* changed movisens_flutter plugin to  ^0.1.5

## 0.1.4

* upgraded carp-mobile-sensing  to 0.6.0  
* updated  json_serializable: ^3.0.0 and json_annotation: ^3.0.0

## 0.1.3

Upgraded movisens flutter plugin to 0.1.4

## 0.1.2

* Upgraded movisens flutter plugin to 0.1.3

## 0.1.1

* Initial release.
