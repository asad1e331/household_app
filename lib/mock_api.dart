// Fake server kept in its own Hive box, so no backend is needed.
import 'package:hive/hive.dart';

import 'household_conflict.dart';

class StaleVersionException implements Exception {}

class MockApi {
  MockApi(this.box);
  final Box box;
  bool failUploads = false; // demo: make every upload fail

  ServerHousehold? _get(String id) {
    final m = box.get(id) as Map?;
    return m == null ? null : ServerHousehold.fromMap(m);
  }

  Future<List<ServerHousehold>> fetchAll() async {
    await Future.delayed(const Duration(milliseconds: 300));
    return box.values.map((m) => ServerHousehold.fromMap(m as Map)).toList();
  }

  /// Rejects a push that is based on an old version (like HTTP 409).
  Future<int> push(QueueItem item, Household? record) async {
    await Future.delayed(const Duration(milliseconds: 300));
    if (failUploads) throw Exception('Simulated upload failure');
    final old = _get(item.id);
    if (old != null && old.version > item.baseVersion) {
      throw StaleVersionException();
    }
    final version = (old?.version ?? 0) + 1;
    final next = ServerHousehold(
      id: item.id,
      name: record?.name ?? old?.name ?? '',
      address: record?.address ?? old?.address ?? '',
      notes: record?.notes ?? old?.notes ?? '',
      version: version,
      deleted: item.op == SyncOp.delete,
    );
    await box.put(item.id, next.toMap());
    return version;
  }

  /// Demo only: pretend someone else edited this household on the server.
  Future<bool> editOnServer(String id) async {
    final old = _get(id);
    if (old == null || old.deleted) return false;
    await box.put(
      id,
      ServerHousehold(
        id: id,
        name: '${old.name} (server edit)',
        address: old.address,
        notes: old.notes,
        version: old.version + 1,
      ).toMap(),
    );
    return true;
  }
}
