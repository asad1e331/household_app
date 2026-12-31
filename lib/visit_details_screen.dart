import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'household_conflict.dart';
import 'household_form.dart';
import 'household_provider.dart';
import 'sync_status_icon.dart';

class VisitDetailsScreen extends StatefulWidget {
  const VisitDetailsScreen({super.key, required this.householdId});

  final String householdId;

  @override
  State<VisitDetailsScreen> createState() => _VisitDetailsScreenState();
}

class _VisitDetailsScreenState extends State<VisitDetailsScreen> {
  bool _busy = false;

  Future<void> _takePhoto() async {
    final provider = context.read<HouseholdProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await provider.addPhoto(widget.householdId);
    } on PlatformException catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e.code == 'camera_access_denied'
            ? 'Camera permission denied. Allow it in Settings.'
            : 'Camera error: ${e.message}'),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Photo not saved: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HouseholdProvider>();
    final household = provider.find(widget.householdId);
    if (household == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This household was deleted.')),
      );
    }
    final photos = provider.photosFor(household.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Visit details'),
        actions: [
          if (!household.deletedLocally)
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => showDialog(
                context: context,
                builder: (_) =>
                    HouseholdForm(household: household, provider: provider),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(household.name, style: Theme.of(context).textTheme.titleLarge),
          Text(household.address),
          const SizedBox(height: 8),
          Text(household.notes),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final photo in photos)
                Column(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              PhotoPreview(file: provider.photoFile(photo)),
                        ),
                      ),
                      child: Image.file(
                        provider.photoFile(photo),
                        width: 88,
                        height: 88,
                        cacheWidth: 264,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox(
                          width: 88,
                          height: 88,
                          child: Icon(Icons.broken_image),
                        ),
                      ),
                    ),
                    Text('${(photo.bytes / 1000).round()} KB'),
                    SyncStatusIcon(provider.photoStatus(photo)),
                    if (provider.photoStatus(photo) == SyncStatus.failed)
                      TextButton(
                        onPressed: () => provider.retryPhoto(photo),
                        child: const Text('Retry'),
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: household.deletedLocally
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _takePhoto,
              icon: const Icon(Icons.camera_alt),
              label: Text(_busy ? 'Working...' : 'Take photo'),
            ),
    );
  }
}

class PhotoPreview extends StatelessWidget {
  const PhotoPreview({super.key, required this.file});

  final File file;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(),
      body: Center(child: InteractiveViewer(child: Image.file(file))),
    );
  }
}
