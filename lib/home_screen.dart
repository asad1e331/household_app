import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'household_conflict.dart';
import 'household_form.dart';
import 'household_provider.dart';
import 'household_tile.dart';
import 'visit_details_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HouseholdProvider>();
    final items = provider.items;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Household Visits'),
        actions: [
          Center(child: Text(provider.online ? 'Online' : 'Offline')),
          Switch(
            value: !provider.offlineMode,
            onChanged: (v) => provider.setOffline(!v),
          ),
        ],
      ),
      body: items.isEmpty
          ? const Center(child: Text('No households yet. Tap + to add one.'))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, i) {
                final h = items[i];
                return HouseholdTile(
                  key: ValueKey(h.id),
                  household: h,
                  pending: provider.pending(h.id),
                  onResolve: (choice) => provider.resolveConflict(h.id, choice),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VisitDetailsScreen(householdId: h.id),
                    ),
                  ),
                  onRetry: provider.sync,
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
