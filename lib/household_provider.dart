import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'conflict_store.dart';
import 'household_conflict.dart';
import 'mock_api.dart';

class HouseholdProvider extends ChangeNotifier {
  HouseholdProvider(this.households, this.queue, Box log, Box server)
      : api = MockApi(server),
        store = ConflictStore(households: households, queue: queue, log: log);

  final Box households;
  final Box queue;
  final MockApi api;
  final ConflictStore store;

  StreamSubscription? _network;
  Timer? _retryTimer;
  bool _hasNetwork = true;
  bool _syncing = false;
  bool _syncAgain = false;
  bool _disposed = false;
  bool offlineMode = false; // demo switch

  bool get online => _hasNetwork && !offlineMode;

  List<Household> get items =>
      households.values.map((m) => Household.fromMap(m as Map)).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  QueueItem? pending(String id) {
    final m = queue.get(id) as Map?;
    return m == null ? null : QueueItem.fromMap(m);
  }

  Future<void> start() async {
    final connectivity = Connectivity();
    _network = connectivity.onConnectivityChanged.listen(_onNetwork);
    _onNetwork(await connectivity.checkConnectivity());
  }

  void _onNetwork(List<ConnectivityResult> results) {
    _hasNetwork = results.any((r) => r != ConnectivityResult.none);
    _notify();
    sync();
  }

  void setOffline(bool value) {
    offlineMode = value;
    _notify();
    sync();
  }

  Future<void> save({
    String? id,
    required String name,
    required String address,
    required String notes,
  }) async {
    final key = id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final m = households.get(key) as Map?;
    final old = m == null ? null : Household.fromMap(m);
    final before = pending(key);
    final base = old?.baseVersion ?? 0;

    await households.put(
      key,
      Household(
        id: key,
        name: name,
        address: address,
        notes: notes,
        baseVersion: base,
        conflict: old?.conflict ?? false,
        conflictServer: old?.conflictServer,
      ).toMap(),
    );
    final create = old == null || before?.op == SyncOp.create;
    await queue.put(
      key,
      QueueItem(
        id: key,
        op: create ? SyncOp.create : SyncOp.update,
        baseVersion: base,
      ).toMap(),
    );
    _notify();
    sync();
  }

  Future<void> delete(Household h) async {
    if (h.conflict) return; // resolve first
    await queue.put(
      h.id,
      QueueItem(id: h.id, op: SyncOp.delete, baseVersion: h.baseVersion).toMap(),
    );
    await households.delete(h.id);
    _notify();
    sync();
  }

  Future<void> resolveConflict(String id, Resolution choice) async {
    await store.resolveConflict(id, choice);
    _notify();
    sync();
  }

  Future<bool> simulateServerEdit(String id) async {
    final done = await api.editOnServer(id);
    if (done) sync();
    return done;
  }

  /// Pull first (finds conflicts), then push the queue.
  Future<void> sync() async {
    if (!online) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    _retryTimer?.cancel();
    try {
      do {
        _syncAgain = false;
        await _pull();
        await _push();
      } while (_syncAgain && online);
    } catch (e) {
      debugPrint('Sync failed: $e');
      _scheduleRetry(1);
    } finally {
      _syncing = false;
      _notify();
    }
  }

  Future<void> _pull() async {
    for (final record in await api.fetchAll()) {
      if (!online) return;
      await store.applyServer(record);
    }
    _notify();
  }

  Future<void> _push() async {
    for (final id in queue.keys.cast<String>().toList()) {
      if (!online) return;
      if (!store.canPush(id)) continue; // waiting for the user
      final raw = queue.get(id) as Map?;
      if (raw == null) continue;
      final item = QueueItem.fromMap(raw);
      final m = households.get(id) as Map?;
      try {
        final version =
            await api.push(item, m == null ? null : Household.fromMap(m));
        await _markSynced(id, raw, version);
      } on StaleVersionException {
        _syncAgain = true; // pull again, which flags the conflict
      } catch (e) {
        debugPrint('Push failed for $id: $e');
        if (!identical(queue.get(id), raw)) continue;
        final attempts = item.attempts + 1;
        await queue.put(id, {...item.toMap(), 'attempts': attempts});
        _scheduleRetry(attempts);
      }
      _notify();
    }
  }

  Future<void> _markSynced(String id, Map sent, int version) async {
    final m = households.get(id) as Map?;
    if (m != null) await households.put(id, {...m, 'baseVersion': version});

    final now = queue.get(id) as Map?;
    if (identical(now, sent)) {
      await queue.delete(id);
    } else if (now != null) {
      // Changed again while sending: keep it, on top of the new version.
      final op = now['op'] == SyncOp.create.name ? SyncOp.update.name : now['op'];
      await queue.put(id, {...now, 'op': op, 'baseVersion': version});
      _syncAgain = true;
    }
  }

  void _scheduleRetry(int attempts) {
    if (_disposed) return;
    _retryTimer?.cancel();
    final seconds = min(60, pow(2, min(attempts, 6)).toInt());
    _retryTimer = Timer(Duration(seconds: seconds), sync);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _network?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
