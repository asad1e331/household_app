// Applies the rules to Hive boxes that store plain maps, keyed by household id.
import 'package:hive/hive.dart';

import 'household_conflict.dart';

class ConflictStore {
  ConflictStore({required this.households, required this.queue, required this.log});

  final Box households;
  final Box queue;
  final Box log; // history of user decisions

  Household? _record(String id) {
    final m = households.get(id) as Map?;
    return m == null ? null : Household.fromMap(m);
  }

  QueueItem? _item(String id) {
    final m = queue.get(id) as Map?;
    return m == null ? null : QueueItem.fromMap(m);
  }

  Future<void> _save(String id, Change c) async {
    // Queue first: if the app dies between writes, the conflict flag is still
    // set, so nothing is pushed and the user can simply choose again.
    final item = c.item;
    item == null ? await queue.delete(id) : await queue.put(id, item.toMap());
    final record = c.record;
    record == null
        ? await households.delete(id)
        : await households.put(id, record.toMap());
  }

  /// Sync service: call during PULL, before pushing the queue.
  Future<void> applyServer(ServerHousehold s) =>
      _save(s.id, mergeServer(_record(s.id), _item(s.id), s));

  /// Sync service: during PUSH, skip items where this is false.
  bool canPush(String id) => !(_record(id)?.conflict ?? false);

  Future<void> resolveConflict(String id, Resolution choice) async {
    final local = _record(id);
    if (local == null || !local.conflict) return; // double tap, already done
    final serverVersion = local.conflictServer!.version;
    await _save(id, resolve(local, choice));
    await log.add({
      'householdId': id,
      'choice': choice.name,
      'serverVersion': serverVersion,
      'resolvedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
