import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ratmap/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Handles Android's 2-step location permission flow (foreground -> "Allow all
/// the time"), notification permission (Android 13+), and the one-time Samsung
/// battery optimization reminder.
abstract final class TrackingPermissions {
  static const String _batteryPromptSeenKey = 'ratmap_battery_prompt_seen_v1';

  /// Requests permissions needed for background recording.
  /// Returns `true` if at least foreground location permission is granted so
  /// the foreground service can start.
  static Future<bool> ensureReady(BuildContext context) async {
    // 1. Notification permission (Android 13+) for the permanent notification.
    final notifPerm =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notifPerm != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    // 2. Step 1: Foreground location permission.
    var locPerm = await Geolocator.checkPermission();
    if (locPerm == LocationPermission.denied) {
      locPerm = await Geolocator.requestPermission();
    }

    if (locPerm == LocationPermission.denied ||
        locPerm == LocationPermission.deniedForever) {
      return false;
    }

    // 3. Step 2: Background location ("Allow all the time") on Android 11+.
    if (locPerm == LocationPermission.whileInUse && context.mounted) {
      await _showBackgroundLocationDialog(context);
    }

    // 4. One-time Samsung battery optimization reminder.
    if (context.mounted) {
      await _maybeShowBatteryDialog(context);
    }

    return true;
  }

  static Future<void> _showBackgroundLocationDialog(
    BuildContext context,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: RatMapColors.bgElevated,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: const Text(
          'Allow background location',
          style: RatMapTypography.headingSection,
        ),
        content: const Text(
          'To keep recording while the screen is off, open Permissions → Location and choose "Allow all the time".',
          style: RatMapTypography.bodyBase,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Later',
              style: RatMapTypography.labelButton.copyWith(
                color: RatMapColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: RatMapColors.brandOlive,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await Geolocator.openAppSettings();
            },
            child: const Text(
              'Open Settings',
              style: RatMapTypography.labelButton,
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _maybeShowBatteryDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_batteryPromptSeenKey) == true) return;
    await prefs.setBool(_batteryPromptSeenKey, true);

    final isIgnoring =
        await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    if (isIgnoring || !context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: RatMapColors.bgElevated,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: const Text(
          'Keep RatMap awake on Samsung',
          style: RatMapTypography.headingSection,
        ),
        content: const Text(
          'Set RatMap battery usage to Unrestricted and exclude it from Sleeping apps so Android does not stop background recording.',
          style: RatMapTypography.bodyBase,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Done',
              style: RatMapTypography.labelButton.copyWith(
                color: RatMapColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: RatMapColors.brandOlive,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await FlutterForegroundTask.requestIgnoreBatteryOptimization();
            },
            child: const Text(
              'Set Unrestricted',
              style: RatMapTypography.labelButton,
            ),
          ),
        ],
      ),
    );
  }
}
