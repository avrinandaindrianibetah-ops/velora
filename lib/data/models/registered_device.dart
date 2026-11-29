import 'package:cloud_firestore/cloud_firestore.dart';

class RegisteredDevice {
  final String deviceId;
  final String deviceName;
  final Timestamp? lastActive;

  const RegisteredDevice({
    required this.deviceId,
    required this.deviceName,
    this.lastActive,
  });

  RegisteredDevice copyWith({
    String? deviceId,
    String? deviceName,
    Timestamp? lastActive,
  }) {
    return RegisteredDevice(
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      lastActive: lastActive ?? this.lastActive,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'deviceName': deviceName,
      'lastActive': lastActive ?? Timestamp.now(),
    };
  }
}

class CurrentDeviceInfo {
  final String deviceId;
  final String deviceName;

  const CurrentDeviceInfo({
    required this.deviceId,
    required this.deviceName,
  });
}
