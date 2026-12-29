import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import 'home_screen.dart';
import 'household_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final households = await Hive.openBox('households');
  final queue = await Hive.openBox('sync_queue');
  final log = await Hive.openBox('conflict_log');
  final server = await Hive.openBox('mock_server');

  runApp(
    ChangeNotifierProvider(
      create: (_) => HouseholdProvider(households, queue, log, server)..start(),
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Household Visits',
        home: HomeScreen(),
      ),
    ),
  );
}
