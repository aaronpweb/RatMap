import 'package:material_ui/material_ui.dart';
import 'package:ratmap/theme/tokens.dart';

/// View-model for the top-center [StatusChip].
class StatusChipData {
  const StatusChipData({required this.tone, required this.label});

  final StatusChipTone tone;
  final String label;

  /// Builds the exact Figma status chip copy & tone from persisted app state.
  factory StatusChipData.fromState({
    required bool isPaused,
    required int unsentCount,
    required DateTime? lastSyncAt,
    required String? lastSyncError,
    DateTime? now,
  }) {
    if (isPaused) {
      return const StatusChipData(
        tone: StatusChipTone.paused,
        label: 'Paused · Not recording',
      );
    }

    if (lastSyncError != null && lastSyncError.isNotEmpty) {
      final suffix = unsentCount > 0 ? ' · $unsentCount waiting' : '';
      return StatusChipData(
        tone: StatusChipTone.syncFailed,
        label: 'Sync failed$suffix',
      );
    }

    if (unsentCount > 0) {
      final noun = unsentCount == 1 ? 'point' : 'points';
      return StatusChipData(
        tone: StatusChipTone.stillOffline,
        label: '$unsentCount $noun waiting',
      );
    }

    return StatusChipData(
      tone: StatusChipTone.recording,
      label: _formatLastSync(lastSyncAt, now ?? DateTime.now()),
    );
  }

  static String _formatLastSync(DateTime? lastSyncAt, DateTime now) {
    if (lastSyncAt == null) return 'Synced just now';
    final diff = now.difference(lastSyncAt);
    if (diff.inSeconds < 60) return 'Synced just now';
    if (diff.inMinutes < 60) return 'Synced ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Synced ${diff.inHours}h ago';
    return 'Synced ${diff.inDays}d ago';
  }
}

/// Top-center status chip matching Figma (`3:17`, `3:37`, `3:57`)
/// with sharp corners, 1px border, and 16x8dp padding.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.data});

  final StatusChipData data;

  @override
  Widget build(BuildContext context) {
    final style = StatusChipStyle.forTone(data.tone);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: RatMapSpacing.lg,
        vertical: RatMapSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: style.background,
        border: Border.all(color: style.border, width: 1),
        borderRadius: BorderRadius.circular(RatMapRadii.none),
      ),
      child: Text(
        data.label,
        style: RatMapTypography.captionStatus.copyWith(color: style.foreground),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
