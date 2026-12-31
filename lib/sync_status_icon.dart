import 'package:flutter/material.dart';

import 'household_conflict.dart';

class SyncStatusIcon extends StatelessWidget {
  const SyncStatusIcon(this.status, {super.key});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      SyncStatus.retrying => const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      SyncStatus.failed => const Icon(Icons.close, color: Colors.red),
      SyncStatus.pending => const Icon(Icons.cloud_upload_outlined),
      SyncStatus.synced =>
        const Icon(Icons.cloud_done_outlined, color: Colors.green),
    };
  }
}
