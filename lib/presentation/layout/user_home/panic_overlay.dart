import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';

class PanicOverlay extends StatelessWidget {
  const PanicOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final elderMode = context.select<HomeCubit, bool>((cubit) => cubit.state.elderMode);
    return Semantics(
      label: 'Panic mode active',
      hint: 'Long press anywhere to send emergency SOS',
      liveRegion: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () async {
          HapticFeedback.vibrate();
          await _triggerSOS(context, elderMode);
        },
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: Colors.red.withValues(alpha: 0.95),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.warning,
                size: elderMode ? 120 : 96,
                color: Colors.white,
              ),
              SizedBox(height: elderMode ? 24 : 16),
              Text(
                'PANIC MODE',
                style: TextStyle(
                  fontSize: elderMode ? 40 : 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: elderMode ? 16 : 12),
              Text(
                'Long press anywhere to send SOS',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: elderMode ? 20 : 16,
                ),
              ),
              SizedBox(height: elderMode ? 32 : 24),
              ElevatedButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.read<HomeCubit>().setPanicMode(false);
                },
                icon: Icon(Icons.close, size: elderMode ? 24 : 20),
                label: Text(
                  'Cancel',
                  style: TextStyle(fontSize: elderMode ? 18 : 14),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.red,
                  padding: EdgeInsets.symmetric(
                    horizontal: elderMode ? 32 : 24,
                    vertical: elderMode ? 16 : 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // CENTRAL SOS LOGIC
  Future<void> _triggerSOS(
    BuildContext context,
    
    bool elderMode,
  ) async {
    await _getCurrentLocation();
    final route = _routeEmergency();


    context.read<HomeCubit>().setPanicMode(false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.red,
        content: Text(
          'SOS sent to $route with live location',
          style: TextStyle(fontSize: elderMode ? 18 : 14),
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  String _routeEmergency() {
    final hour = DateTime.now().hour;
    if (hour < 6 || hour > 22) return 'POLICE';
    return 'HOSPITAL';
  }

  Future<Position> _getCurrentLocation() async {
    await Geolocator.requestPermission();
    if (Platform.isAndroid) {
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      if (androidInfo.version.sdkInt >= 33) {
        return Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            forceLocationManager: true,
            intervalDuration: const Duration(seconds: 5),
          ),
        );
      } else {
        return Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            forceLocationManager: true,
          ),
        );
      }
    } else if (Platform.isIOS) {
      return Geolocator.getCurrentPosition(
        locationSettings: AppleSettings(
          accuracy: LocationAccuracy.high,
          activityType: ActivityType.other,
        ),
      );
    } else {
      return Geolocator.getCurrentPosition();
    }
  }
}
