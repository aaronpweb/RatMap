import 'package:material_ui/material_ui.dart';
import 'package:ratmap/data/db/app_database.dart';
import 'package:ratmap/map/map_screen.dart';
import 'package:ratmap/theme/tokens.dart';
import 'package:ratmap/tracking/foreground_service.dart';
import 'package:ratmap/widgets/splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  RatMapTrackingService.init();
  final database = AppDatabase();
  runApp(RatMapApp(database: database));
}

class RatMapApp extends StatefulWidget {
  const RatMapApp({
    super.key,
    required this.database,
    this.splashStepDuration = const Duration(milliseconds: 280),
    this.enableTracking = true,
    this.mapBuilder,
  });

  final AppDatabase database;
  final Duration splashStepDuration;
  final bool enableTracking;
  final WidgetBuilder? mapBuilder;

  @override
  State<RatMapApp> createState() => _RatMapAppState();
}

class _RatMapAppState extends State<RatMapApp> {
  bool _showSplash = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RatMap',
      debugShowCheckedModeBanner: false,
      theme: RatMapTheme.light(),
      home: _showSplash
          ? SplashScreen(
              stepDuration: widget.splashStepDuration,
              onFinished: () {
                if (mounted) {
                  setState(() => _showSplash = false);
                }
              },
            )
          : MapScreen(
              database: widget.database,
              enableTracking: widget.enableTracking,
              mapBuilder: widget.mapBuilder,
            ),
    );
  }
}
