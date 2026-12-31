import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'conflict_store.dart';
import 'household_conflict.dart';
import 'mock_api.dart';
import 'photo_service.dart';
import 'retry_policy.dart';
import 'visit_photo.dart';

class HouseholdProvider extends ChangeNotifier {
  HouseholdProvider(this.households, this.queue, Box log, Box server,
      this.photos, Box serverPhotos, this.photoService)
      : serverPhotos = serverPhotos,
        api = MockApi(server),
        store = ConflictStore(households: households, queue: queue, log: log);

  final Box households;
  final Box queue;
  final MockApi api;
  final ConflictStore store;
  final Box photos;
  final Box serverPhotos; // mock server side of photo uploads
  final PhotoService photoService;

  static const _photoPrefix = 'photo:';

  Household? find(String id) {
    final m = households.get(id) as Map?;
    return m == null ? null : Household.fromMap(m);
  }

  List<VisitPhoto> photosFor(String householdId) => photos.values
      .map((m) => VisitPhoto.fromMap(m as Map))
      .where((p) => p.householdId == householdId)
      .toList();

  File photoFile(VisitPhoto photo) => photoService.fileFor(photo);

  SyncStatus photoStatus(VisitPhoto photo) =>
      statusOf('$_photoPrefix${photo.id}');

  Future<void> retryPhoto(VisitPhoto photo) =>
      retry('$_photoPrefix${photo.id}');

  Future<void> addPhoto(String householdId) async {
    final original = await photoService.capture();
    if (original == null) return; // cancelled
    final photo = await photoService.save(original, householdId);
    await photos.put(photo.id, photo.toMap());
    await queue.put('$_photoPrefix${photo.id}', {'id': photo.id, 'attempts': 0});
    _notify();
    sync();
  }

  Future<void> _pushPhoto(String key) async {
    final item = queue.get(key) as Map?;
    if (item == null) return;
    final m = photos.get(item['id']) as Map?;
    if (m == null) {
      await queue.delete(key);
      return;
    }
    final photo = VisitPhoto.fromMap(m);
    // The household must reach the server first (also waits on conflicts).
    if (queue.containsKey(photo.householdId)) return;
    if (!isDue(item, DateTime.now())) return;
    _sending.add(key);
    _notify();
    try {
      if (api.failUploads) throw Exception('Simulated upload failure');
      final bytes = await photoService.fileFor(photo).readAsBytes();
      await serverPhotos.put(photo.id,
          {'householdId': photo.householdId, 'bytes': bytes.length});
      await queue.delete(key);
    } catch (e) {
      debugPrint('Photo upload failed: $e');
      await queue.put(key, afterFailure(item, DateTime.now()));
    } finally {
      _sending.remove(key);
    }
  }

  /// Removes photos of households that are gone for good.
  Future<void> _removeOrphanPhotos() async {
    for (final m in photos.values.toList()) {
      final photo = VisitPhoto.fromMap(m as Map);
      if (households.containsKey(photo.householdId) ||
          queue.containsKey(photo.householdId)) continue;
      await queue.delete('$_photoPrefix${photo.id}');
      await photos.delete(photo.id);
      await photoService.delete(photo);
    }
  }

  StreamSubscription? _network;
  Timer? _retryTimer;
  bool _hasNetwork = true;
  bool _syncing = false;
  bool _syncAgain = false;
  bool _disposed = false;
  bool offlineMode = false; // demo switch
  final _sending = <String>{}; // queue keys being uploaded right now

  bool get online => _hasNetwork && !offlineMode;

  List<Household> get items => households.values
      .map((m) => Household.fromMap(m as Map))
      .map((h) => h.withSyncStatus(statusOf(h.id)))
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  SyncStatus statusOf(String key) {
    final m = queue.get(key) as Map?;
    if (m == null) return SyncStatus.synced;
    if (isFailed(m)) return SyncStatus.failed;
    if (_sending.contains(key) || (m['attempts'] as int? ?? 0) > 0) {
      return SyncStatus.retrying;
    }
    return SyncStatus.pending;
  }

  /// Deletes that have not reached the server yet (no record left to show).
  List<String> get unsyncedDeletes => queue.keys
      .cast<String>()
      .where((id) => !id.startsWith(_photoPrefix))
      .where((id) => !households.containsKey(id))
      .toList();

  /// Manual retry: gives the item five new attempts.
  Future<void> retry(String key) async {
    final m = queue.get(key) as Map?;
    if (m == null) return;
    await queue.put(key, {...m, 'attempts': 0, 'nextRetryAt': null});
    _notify();
    sync();
  }

  void setFailUploads(bool value) {
    api.failUploads = value;
    _notify();
    sync();
  }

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
    var pullFailed = false;
    try {
      do {
        _syncAgain = false;
        await _pull();
        await _push();
        await _removeOrphanPhotos();
      } while (_syncAgain && online);
    } catch (e) {
      debugPrint('Sync failed: $e');
      pullFailed = true;
    } finally {
      _syncing = false;
      _scheduleNextRetry(pullFailed);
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
      if (id.startsWith(_photoPrefix)) {
        await _pushPhoto(id);
        _notify();
        continue;
      }
      if (!store.canPush(id)) continue; // waiting for the user
      final raw = queue.get(id) as Map?;
      if (raw == null || !isDue(raw, DateTime.now())) continue;
      _sending.add(id);
      _notify();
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
        // Skip if the user changed the item while it was being sent.
        if (identical(queue.get(id), raw)) {
          await queue.put(id, afterFailure(raw, DateTime.now()));
        }
      } finally {
        _sending.remove(id);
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

  /// One timer, set for the item that is due first.
  void _scheduleNextRetry(bool pullFailed) {
    if (_disposed) return;
    _retryTimer?.cancel();
    int? earliest;
    for (final key in queue.keys.cast<String>()) {
      final m = queue.get(key) as Map;
      final next = m['nextRetryAt'] as int?;
      if (next == null || isFailed(m) || _isBlocked(key, m)) continue;
      if (earliest == null || next < earliest) earliest = next;
    }
    if (earliest != null) {
      final wait = earliest - DateTime.now().millisecondsSinceEpoch;
      _retryTimer = Timer(Duration(milliseconds: wait), sync);
    } else if (pullFailed) {
      _retryTimer = Timer(const Duration(seconds: 30), sync);
    }
  }

  /// Waiting for the user or for another item, so no timer is needed.
  bool _isBlocked(String key, Map item) {
    if (!key.startsWith(_photoPrefix)) return !store.canPush(key);
    final photo = photos.get(item['id']) as Map?;
    return photo != null && queue.containsKey(photo['householdId']);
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
