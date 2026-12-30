import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'home_screen.dart';
import 'household_provider.dart';
import 'photo_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final households = await Hive.openBox('households');
  final queue = await Hive.openBox('sync_queue');
  final log = await Hive.openBox('conflict_log');
  final server = await Hive.openBox('mock_server');

  final photos = await Hive.openBox('photos');
  final serverPhotos = await Hive.openBox('mock_server_photos');
  final documents = await getApplicationDocumentsDirectory();

  runApp(
    ChangeNotifierProvider(
      create: (_) => HouseholdProvider(households, queue, log, server, photos,
          serverPhotos, PhotoService(documents))
        ..start(),
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Household Visits',
        home: HomeScreen(),
      ),
    ),
  );
}
