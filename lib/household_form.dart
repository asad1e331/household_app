import 'package:flutter/material.dart';

import 'household_conflict.dart';
import 'household_provider.dart';

class HouseholdForm extends StatefulWidget {
  const HouseholdForm({super.key, this.household, required this.provider});

  final Household? household;
  final HouseholdProvider provider;

  @override
  State<HouseholdForm> createState() => _HouseholdFormState();
}

class _HouseholdFormState extends State<HouseholdForm> {
  late final _name = TextEditingController(text: widget.household?.name);
  late final _address = TextEditingController(text: widget.household?.address);
  late final _notes = TextEditingController(text: widget.household?.notes);

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return;
    widget.provider.save(
      id: widget.household?.id,
      name: _name.text.trim(),
      address: _address.text.trim(),
      notes: _notes.text.trim(),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.household == null ? 'Add household' : 'Edit household'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Visit notes'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
