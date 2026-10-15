import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/missing_config_screen.dart';
import 'core/config/supabase_setup.dart';
import 'core/data/app_database.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/stores/data/store_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!isAppConfigured) {
    runApp(MaterialApp(theme: AppTheme.light, home: const MissingConfigScreen()));
    return;
  }

  await initSupabase();
  // Database trên máy (PowerSync) cho toàn bộ bảng.
  await openAppDatabase();

  final auth = AuthRepository(Supabase.instance.client.auth);
  final session = StoreSession(Supabase.instance.client.auth);
  runApp(MyApp(router: createRouter(auth, session)));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Bakery ERP',
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
    );
  }
}
