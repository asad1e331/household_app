import 'package:flutter/material.dart';

import 'household_conflict.dart';

class HouseholdTile extends StatelessWidget {
  const HouseholdTile({
    super.key,
    required this.household,
    required this.onResolve,
    this.onTap,
    this.pending,
    this.onRetry,
    this.onDelete,
    this.onServerEdit,
  });

  final Household household;
  final Future<void> Function(Resolution) onResolve;
  final VoidCallback? onTap;
  final QueueItem? pending;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;
  final VoidCallback? onServerEdit;

  String get _status {
    if (household.conflict) return 'Conflict';
    if (pending == null) return 'Synced';
    return pending!.attempts > 0 ? 'Sync failed' : 'Waiting to sync';
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(household.name),
      subtitle: Text(
        '${household.deletedLocally ? 'Deleted on this device, changed on server' : household.address}\n$_status',
      ),
      isThreeLine: true,
      onTap: household.deletedLocally ? null : onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (household.conflict)
            IconButton(
              icon: const Icon(Icons.error, color: Colors.red),
              tooltip: 'Resolve conflict',
              onPressed: () => _openDialog(context),
            )
          else ...[
            if (pending != null && pending!.attempts > 0)
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Retry',
                onPressed: onRetry,
              ),
            PopupMenuButton<String>(
              onSelected: (v) =>
                  v == 'delete' ? onDelete?.call() : onServerEdit?.call(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'server', child: Text('Change on server (demo)')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openDialog(BuildContext context) async {
    final server = household.conflictServer;
    if (server == null) return;

    final choice = await showDialog<Resolution>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sync conflict'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('On this device',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Text(household.deletedLocally
                  ? 'Deleted'
                  : '${household.name}\n${household.address}\n${household.notes}'),
              const SizedBox(height: 12),
              const Text('On server',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Text(server.deleted
                  ? 'Deleted'
                  : '${server.name}\n${server.address}\n${server.notes}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, Resolution.keepLocal),
            child: const Text('Keep Local'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, Resolution.acceptServer),
            child: const Text('Accept Server'),
          ),
        ],
      ),
    );

    if (choice != null) await onResolve(choice); // null = dismissed
  }
}
