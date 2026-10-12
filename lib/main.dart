import 'package:flutter/material.dart';

import 'features/spike_offline/spike_db.dart';
import 'features/spike_offline/spike_screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // TẠM THỜI: mở thẳng vào bản thử offline (spike). Sẽ đổi lại sau.
  if (spikeConfigured) {
    await openSpikeDatabase();
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'bakery_erp',
      theme: ThemeData(colorSchemeSeed: Colors.brown, fontFamily: 'Inter'),
      home: spikeConfigured ? const SpikeGate() : const SpikeMissingConfigScreen(),
    );
  }
}
