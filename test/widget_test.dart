import 'package:flutter_test/flutter_test.dart';
import 'package:household_app/household_conflict.dart';

const local = Household(
    id: '1', name: 'Local', address: 'A', notes: '', baseVersion: 1);
const pending = QueueItem(id: '1', op: SyncOp.update, baseVersion: 1);
const server = ServerHousehold(
    id: '1', name: 'Server', address: 'A', notes: '', version: 2);

void main() {
  test('flags a conflict when both sides changed', () {
    final c = mergeServer(local, pending, server);
    expect(c.record!.conflict, isTrue);
    expect(c.record!.name, 'Local');
  });

  test('applies server data when there is no local change', () {
    final c = mergeServer(local, null, server);
    expect(c.record!.conflict, isFalse);
    expect(c.record!.name, 'Server');
  });

  test('Keep Local queues a push on the new server version', () {
    final flagged = mergeServer(local, pending, server).record!;
    final c = resolve(flagged, Resolution.keepLocal);
    expect(c.record!.conflict, isFalse);
    expect(c.record!.name, 'Local');
    expect(c.item!.baseVersion, 2);
  });

  test('Accept Server replaces the record and drops the queue item', () {
    final flagged = mergeServer(local, pending, server).record!;
    final c = resolve(flagged, Resolution.acceptServer);
    expect(c.record!.name, 'Server');
    expect(c.item, isNull);
  });

  test('local delete against server edit is a conflict', () {
    const delete = QueueItem(id: '1', op: SyncOp.delete, baseVersion: 1);
    final c = mergeServer(null, delete, server);
    expect(c.record!.conflict, isTrue);
    expect(c.record!.deletedLocally, isTrue);
  });
}
