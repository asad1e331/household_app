// Conflict model + rules. Pure Dart: no Flutter or Hive imports, so it is easy to test.

enum SyncOp { create, update, delete }

enum Resolution { keepLocal, acceptServer }

enum SyncStatus { synced, pending, retrying, failed }

class ServerHousehold {
  const ServerHousehold({
    required this.id,
    required this.name,
    required this.address,
    required this.notes,
    required this.version,
    this.deleted = false,
  });

  final String id, name, address, notes;
  final int version; // server increases this on every change
  final bool deleted;

  factory ServerHousehold.fromMap(Map m) => ServerHousehold(
        id: m['id'] as String,
        name: m['name'] as String? ?? '',
        address: m['address'] as String? ?? '',
        notes: m['notes'] as String? ?? '',
        version: m['version'] as int? ?? 0,
        deleted: m['deleted'] as bool? ?? false,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'address': address,
        'notes': notes,
        'version': version,
        'deleted': deleted,
      };
}

class Household {
  const Household({
    required this.id,
    required this.name,
    required this.address,
    required this.notes,
    this.baseVersion = 0,
    this.conflict = false,
    this.conflictServer,
    this.deletedLocally = false,
    this.syncStatus = SyncStatus.synced,
  });

  final String id, name, address, notes;
  final int baseVersion; // server version the local copy is based on
  final bool conflict;
  final ServerHousehold? conflictServer; // kept so it can be resolved offline
  final bool deletedLocally; // local delete clashed with a server change
  final SyncStatus syncStatus; // worked out from the queue, not saved

  Household withSyncStatus(SyncStatus status) => Household(
        id: id,
        name: name,
        address: address,
        notes: notes,
        baseVersion: baseVersion,
        conflict: conflict,
        conflictServer: conflictServer,
        deletedLocally: deletedLocally,
        syncStatus: status,
      );

  factory Household.fromServer(ServerHousehold s) => Household(
        id: s.id,
        name: s.name,
        address: s.address,
        notes: s.notes,
        baseVersion: s.version,
      );

  factory Household.fromMap(Map m) => Household(
        id: m['id'] as String,
        name: m['name'] as String? ?? '',
        address: m['address'] as String? ?? '',
        notes: m['notes'] as String? ?? '',
        baseVersion: m['baseVersion'] as int? ?? 0,
        conflict: m['conflict'] as bool? ?? false, // old records: false
        conflictServer: m['conflictServer'] == null
            ? null
            : ServerHousehold.fromMap(m['conflictServer'] as Map),
        deletedLocally: m['deletedLocally'] as bool? ?? false,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'address': address,
        'notes': notes,
        'baseVersion': baseVersion,
        'conflict': conflict,
        'conflictServer': conflictServer?.toMap(),
        'deletedLocally': deletedLocally,
      };

  bool sameContent(ServerHousehold s) =>
      name == s.name && address == s.address && notes == s.notes;
}

class QueueItem {
  const QueueItem({
    required this.id,
    required this.op,
    required this.baseVersion,
    this.attempts = 0,
    this.nextRetryAt,
  });

  final String id; // household id: one pending item per household
  final SyncOp op;
  final int baseVersion;
  final int attempts;
  final int? nextRetryAt; // milliseconds since epoch

  factory QueueItem.fromMap(Map m) => QueueItem(
        id: m['id'] as String,
        op: SyncOp.values.byName(m['op'] as String),
        baseVersion: m['baseVersion'] as int? ?? 0,
        attempts: m['attempts'] as int? ?? 0,
        nextRetryAt: m['nextRetryAt'] as int?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'op': op.name,
        'baseVersion': baseVersion,
        'attempts': attempts,
        'nextRetryAt': nextRetryAt,
      };
}

/// What the boxes should contain afterwards. null means "remove".
class Change {
  const Change(this.record, this.item);
  final Household? record;
  final QueueItem? item;
}

/// Call for every record pulled from the server.
Change mergeServer(Household? local, QueueItem? pending, ServerHousehold server) {
  final unchanged = Change(local, pending);
  final known = local?.baseVersion ?? pending?.baseVersion ?? 0;
  final seen = local?.conflictServer?.version ?? 0;

  // Old or already-seen data.
  if ((local != null || pending != null) &&
      (server.version <= known || server.version < seen)) {
    return unchanged;
  }

  final fromServer = server.deleted ? null : Household.fromServer(server);
  final hasLocalChange = pending != null || (local?.conflict ?? false);
  if (!hasLocalChange) return Change(fromServer, null);

  final localDelete =
      pending?.op == SyncOp.delete || (local?.deletedLocally ?? false);

  // Both sides ended up the same: nothing to ask the user.
  if (localDelete && server.deleted) return const Change(null, null);
  if (!localDelete && !server.deleted && local!.sameContent(server)) {
    return Change(fromServer, null);
  }

  final shown = local ?? Household.fromServer(server);
  return Change(
    Household(
      id: shown.id,
      name: shown.name,
      address: shown.address,
      notes: shown.notes,
      baseVersion: known,
      conflict: true,
      conflictServer: server,
      deletedLocally: localDelete,
    ),
    pending,
  );
}

/// Call when the user picks an option in the dialog.
Change resolve(Household local, Resolution choice) {
  final server = local.conflictServer;
  if (!local.conflict || server == null) {
    throw StateError('Household ${local.id} has no conflict');
  }

  if (choice == Resolution.acceptServer) {
    return Change(server.deleted ? null : Household.fromServer(server), null);
  }

  // Keep Local: rebase on the server version and queue a fresh push.
  if (local.deletedLocally) {
    return Change(
      null,
      QueueItem(id: local.id, op: SyncOp.delete, baseVersion: server.version),
    );
  }
  return Change(
    Household(
      id: local.id,
      name: local.name,
      address: local.address,
      notes: local.notes,
      baseVersion: server.version,
    ),
    QueueItem(
      id: local.id,
      op: server.deleted ? SyncOp.create : SyncOp.update,
      baseVersion: server.version,
    ),
  );
}
