import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';

enum BleAccess { granted, denied, unsupported }

/// A genuine broadcast, and the Bluetooth address to connect to its sensor.
typedef HeardSensorPacket = ({SensorAlertPacket packet, String remoteId});

/// Listens for signed flood sensor broadcasts over Bluetooth. Needs no network
/// and no connection to the sensor.
class BleAlertScanner {
  /// The genuine packets heard; anything forged or corrupt is dropped.
  Stream<HeardSensorPacket> get packets => FlutterBluePlus.onScanResults
      .expand((results) => results)
      .expand((result) {
        final bytes = result
            .advertisementData
            .manufacturerData[SensorAlertPacket.companyId];
        final packet = bytes == null ? null : SensorAlertPacket.tryParse(bytes);
        return [
          if (packet != null)
            (packet: packet, remoteId: result.device.remoteId.str),
        ];
      });

  /// Whether Bluetooth is on, starting with the current state.
  Stream<bool> get bluetoothOn => FlutterBluePlus.adapterState
      .where((state) => state != BluetoothAdapterState.unknown)
      .map((state) => state == BluetoothAdapterState.on)
      .distinct();

  Future<BleAccess> requestAccess() async {
    if (!await FlutterBluePlus.isSupported) return BleAccess.unsupported;
    if (!Platform.isAndroid)
      return BleAccess.granted; // iOS prompts on first use
    final permissions = await _androidUsesLocationToScan()
        ? [Permission.locationWhenInUse]
        : [Permission.bluetoothScan, Permission.bluetoothConnect];
    final results = await permissions.request();
    return results.values.every((status) => status.isGranted)
        ? BleAccess.granted
        : BleAccess.denied;
  }

  Future<void> startScan() async {
    await FlutterBluePlus.startScan(
      withMsd: [MsdFilter(SensorAlertPacket.companyId)],
      // Every broadcast is a new reading, so duplicates must not be dropped.
      continuousUpdates: true,
      oneByOne: true,
      androidCheckLocationServices:
          Platform.isAndroid && await _androidUsesLocationToScan(),
    );
  }

  Future<void> stopScan() => FlutterBluePlus.stopScan();

  /// Android 11 and older need location access for Bluetooth scanning.
  Future<bool> _androidUsesLocationToScan() async {
    final android = await DeviceInfoPlugin().androidInfo;
    return android.version.sdkInt <= 30;
  }
}
