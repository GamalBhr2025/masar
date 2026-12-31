import 'dart:collection';

/// Lightweight in-memory Offline-First queue for field actions taken while
/// the device loses connectivity. Actions are drained in FIFO order once the
/// connection is restored.
class OfflinePendingAction {
  final String id;
  final String label;
  final Future<void> Function() execute;
  final DateTime queuedAt;
  int attempts;

  OfflinePendingAction({
    required this.id,
    required this.label,
    required this.execute,
    DateTime? queuedAt,
    this.attempts = 0,
  }) : queuedAt = queuedAt ?? DateTime.now();
}

class OfflineQueueService {
  OfflineQueueService._();
  static final OfflineQueueService instance = OfflineQueueService._();

  final Queue<OfflinePendingAction> _queue = Queue<OfflinePendingAction>();
  bool _syncing = false;

  int get pendingCount => _queue.length;
  bool get isSyncing => _syncing;
  List<OfflinePendingAction> get pendingActions => List.unmodifiable(_queue);

  void enqueue({
    required String id,
    required String label,
    required Future<void> Function() execute,
  }) {
    _queue.add(OfflinePendingAction(id: id, label: label, execute: execute));
  }

  /// Attempts to flush all queued actions in FIFO order.
  /// Returns the number of actions successfully synced.
  Future<int> flush() async {
    if (_syncing || _queue.isEmpty) return 0;
    _syncing = true;
    int synced = 0;
    try {
      while (_queue.isNotEmpty) {
        final action = _queue.first;
        action.attempts += 1;
        try {
          await action.execute();
          _queue.removeFirst();
          synced += 1;
        } catch (_) {
          // Stop flushing on connectivity failure so order is preserved.
          break;
        }
      }
    } finally {
      _syncing = false;
    }
    return synced;
  }

  void clear() => _queue.clear();
}
