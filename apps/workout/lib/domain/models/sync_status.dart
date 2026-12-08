/// 동기화 단계.
enum SyncPhase { idle, syncing, offline, authRequired, error }

/// 동기화 상태(화면 배지·설정 화면용).
class SyncStatus {
  const SyncStatus({
    required this.phase,
    required this.pendingCount,
    this.lastSyncedAt,
  });

  static const initial = SyncStatus(phase: SyncPhase.idle, pendingCount: 0);

  final SyncPhase phase;

  /// is_dirty 행 수(거부된 행 제외)
  final int pendingCount;

  /// 시각 포함(현지)
  final DateTime? lastSyncedAt;

  SyncStatus copyWith({
    SyncPhase? phase,
    int? pendingCount,
    DateTime? lastSyncedAt,
  }) => SyncStatus(
    phase: phase ?? this.phase,
    pendingCount: pendingCount ?? this.pendingCount,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is SyncStatus &&
      other.phase == phase &&
      other.pendingCount == pendingCount &&
      other.lastSyncedAt == lastSyncedAt;

  @override
  int get hashCode => Object.hash(phase, pendingCount, lastSyncedAt);

  @override
  String toString() =>
      'SyncStatus(${phase.name}, pending: $pendingCount, last: $lastSyncedAt)';
}
