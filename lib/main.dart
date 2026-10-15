import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/missing_config_screen.dart';
import 'core/config/supabase_setup.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/spike_offline/spike_db.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!isAppConfigured) {
    runApp(MaterialApp(theme: AppTheme.light, home: const MissingConfigScreen()));
    return;
  }

  await initSupabase();
  // TẠM: database PowerSync của bản thử (sẽ thay bằng database chính ở bước sau).
  await openSpikeDatabase();

  final auth = AuthRepository(Supabase.instance.client.auth);
  runApp(MyApp(router: createRouter(auth)));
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
