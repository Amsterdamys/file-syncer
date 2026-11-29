import 'package:flutter/services.dart';

/// The channel that `MainActivity.kt` answers.
const MethodChannel phoneChannel = MethodChannel('screensync/phone');

/// What the phone calls itself in its own settings, e.g. "Xiaomi 11T Pro".
Future<String> phoneDeviceName() async =>
    await phoneChannel.invokeMethod<String>('deviceName') ?? '';
