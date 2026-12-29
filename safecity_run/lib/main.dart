import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/config.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'state/alerts_provider.dart';
import 'state/auth_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  await ApiConfig.load();
  final auth = AuthProvider();
  await auth.init(); // reprend la session mémorisée si elle est encore valide
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<AlertsProvider>(create: (_) => AlertsProvider(auth)),
      ],
      child: SafeCityApp(auth: auth),
    ),
  );
}

class SafeCityApp extends StatefulWidget {
  const SafeCityApp({super.key, required this.auth});
  final AuthProvider auth;

  @override
  State<SafeCityApp> createState() => _SafeCityAppState();
}

class _SafeCityAppState extends State<SafeCityApp> {
  late final GoRouter _router = buildRouter(widget.auth);

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'SafeCity',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: _router,
      );
}
