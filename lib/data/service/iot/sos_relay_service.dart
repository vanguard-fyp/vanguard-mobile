import 'dart:convert';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

enum SosSensorState { waiting, delivered, rejected, full }

/// The sensor's report on one SOS.
class SosSensorUpdate {
  const SosSensorUpdate(this.requestId, this.state, this.reference);

  final String requestId;
  final SosSensorState state;
  final String? reference;

  /// Parses `id|state|reference`, or returns null if it isn't one.
  static SosSensorUpdate? tryParse(List<int> bytes) {
    final parts = utf8.decode(bytes, allowMalformed: true).split('|');
    if (parts.length != 3) return null;
    final state = SosSensorState.values.asNameMap()[parts[1]];
    if (state == null) return null;
    return SosSensorUpdate(parts[0], state, parts[2].isEmpty ? null : parts[2]);
  }
}

/// A Bluetooth connection to one sensor, ready to take an SOS.
abstract class SosRelayLink {
  /// Ends when the connection does.
  Stream<SosSensorUpdate> get updates;

  /// Completes once the sensor has acknowledged the write.
  Future<void> send(List<int> packet);

  Future<void> close();
}

/// Connects to a flood sensor's SOS service.
class SosRelayService {
  static final _service = Guid('7a1c0f10-6b1e-4d9a-9c35-2f6f3b8e4a01');
  static final _sosWrite = Guid('7a1c0f10-6b1e-4d9a-9c35-2f6f3b8e4a02');
  static final _sosStatus = Guid('7a1c0f10-6b1e-4d9a-9c35-2f6f3b8e4a03');

  Future<SosRelayLink> connect(String remoteId) async {
    final device = BluetoothDevice.fromId(remoteId);
    await device.connect(
      license: License.nonprofit,
      timeout: const Duration(seconds: 10),
    );
    try {
      final services = await device.discoverServices();
      final service = services.firstWhere((s) => s.serviceUuid == _service);
      BluetoothCharacteristic characteristic(Guid uuid) => service
          .characteristics
          .firstWhere((c) => c.characteristicUuid == uuid);
      final status = characteristic(_sosStatus);
      await status.setNotifyValue(true);
      return _BluetoothLink(device, characteristic(_sosWrite), status);
    } catch (_) {
      await device.disconnect();
      rethrow;
    }
  }
}

class _BluetoothLink implements SosRelayLink {
  _BluetoothLink(this._device, this._write, this._status);

  final BluetoothDevice _device;
  final BluetoothCharacteristic _write;
  final BluetoothCharacteristic _status;

  @override
  Stream<SosSensorUpdate> get updates => _status.onValueReceived
      .map(SosSensorUpdate.tryParse)
      .where((update) => update != null)
      .map((update) => update!)
      .takeWhile((_) => _device.isConnected);

  @override
  Future<void> send(List<int> packet) =>
      _write.write(packet, allowLongWrite: true);

  @override
  Future<void> close() => _device.disconnect();
}
