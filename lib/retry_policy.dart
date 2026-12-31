// Retry rules for items in the sync queue. Pure Dart.

const maxSyncAttempts = 5;

/// Wait after the Nth failed attempt: 2^N seconds (2, 4, 8, 16).
/// Returns null when no more automatic retries are allowed.
Duration? backoffDelay(int failedAttempts) {
  if (failedAttempts < 1 || failedAttempts >= maxSyncAttempts) return null;
  return Duration(seconds: 1 << failedAttempts);
}

bool isFailed(Map item) =>
    (item['attempts'] as int? ?? 0) >= maxSyncAttempts;

/// True if the item may be sent now.
bool isDue(Map item, DateTime now) {
  if (isFailed(item)) return false;
  final next = item['nextRetryAt'] as int?;
  return next == null || now.millisecondsSinceEpoch >= next;
}

/// The queue item to store after a failed attempt.
Map<String, dynamic> afterFailure(Map item, DateTime now) {
  final attempts = (item['attempts'] as int? ?? 0) + 1;
  final delay = backoffDelay(attempts);
  return {
    ...Map<String, dynamic>.from(item),
    'attempts': attempts,
    'nextRetryAt':
        delay == null ? null : now.add(delay).millisecondsSinceEpoch,
  };
}
