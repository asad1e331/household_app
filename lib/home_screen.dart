import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'household_conflict.dart';
import 'household_form.dart';
import 'household_provider.dart';
import 'sync_status_icon.dart';
import 'household_tile.dart';
import 'visit_details_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HouseholdProvider>();
    final items = provider.items;
    final deletes = provider.unsyncedDeletes;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Household Visits'),
        actions: [
          IconButton(
            icon: Icon(Icons.bug_report,
                color: provider.api.failUploads ? Colors.red : null),
            tooltip: 'Simulate upload failure (demo)',
            onPressed: () =>
                provider.setFailUploads(!provider.api.failUploads),
          ),
          Center(child: Text(provider.online ? 'Online' : 'Offline')),
          Switch(
            value: !provider.offlineMode,
            onChanged: (v) => provider.setOffline(!v),
          ),
        ],
      ),
      body: items.isEmpty && deletes.isEmpty
          ? const Center(child: Text('No households yet. Tap + to add one.'))
          : ListView.builder(
              itemCount: items.length + deletes.length,
              itemBuilder: (context, i) {
                if (i >= items.length) {
                  final id = deletes[i - items.length];
                  final status = provider.statusOf(id);
                  return ListTile(
                    title: const Text('Deleted household'),
                    subtitle: const Text('Delete not synced yet'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SyncStatusIcon(status),
                        if (status == SyncStatus.failed)
                          IconButton(
                            icon: const Icon(Icons.refresh),
                            tooltip: 'Retry',
                            onPressed: () => provider.retry(id),
                          ),
                      ],
                    ),
                  );
                }
                final h = items[i];
                return HouseholdTile(
                  key: ValueKey(h.id),
                  household: h,
                  onResolve: (choice) => provider.resolveConflict(h.id, choice),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VisitDetailsScreen(householdId: h.id),
                    ),
                  ),
                  onRetry: () => provider.retry(h.id),
                  onDelete: () => provider.delete(h),
                  onServerEdit: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final done = await provider.simulateServerEdit(h.id);
                    if (!done) {
                      messenger.showSnackBar(const SnackBar(
                          content: Text('Sync this household first')));
                    }
                  },
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openForm(context, null),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _openForm(BuildContext context, Household? household) {
    showDialog(
      context: context,
      builder: (_) => HouseholdForm(
        household: household,
        provider: context.read<HouseholdProvider>(),
      ),
    );
  }
}
