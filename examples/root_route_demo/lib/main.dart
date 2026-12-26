import 'package:flutter/material.dart';
import 'package:rxflare/rxflare.dart';

const initialRoute = String.fromEnvironment(
  'INITIAL_ROUTE',
  defaultValue: '/',
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RootRouteDemoApp());
}

class RootRouteDemoApp extends StatelessWidget {
  const RootRouteDemoApp({super.key});

  static final routes = <String, RxRoute>{
    '/': RxRoute(builder: () => const DemoPage(
      title: 'ROOT ROUTE /',
      description: 'If this page is visible, initial route / resolved correctly.',
    )),
    '/home': RxRoute(builder: () => const DemoPage(
      title: 'HOME ROUTE /home',
      description: 'The named non-root route resolved correctly.',
    )),
    '/detail': RxRoute(builder: () => const DemoPage(
      title: 'DETAIL ROUTE /detail',
      description: 'Navigation to another route resolved correctly.',
    )),
  };

  @override
  Widget build(BuildContext context) {
    return RxWidgetsApp(
      title: 'RxFlare Root Route Demo',
      initialRoute: initialRoute,
      routes: routes,
      color: Colors.blue,
      builder: (context, child) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: child ?? const SizedBox.shrink(),
      ),
    );
  }
}

class DemoPage extends StatelessWidget {
  const DemoPage({
    required this.title,
    required this.description,
    super.key,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('RxFlare Router Repro')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 12),
                Text(description, textAlign: TextAlign.center),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: () => rxr.to('/'),
                  child: const Text('Navigate to /'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => rxr.to('/home'),
                  child: const Text('Navigate to /home'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => rxr.to('/detail'),
                  child: const Text('Navigate to /detail'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: rxr.back,
                  child: const Text('Back'),
                ),
                const SizedBox(height: 20),
                SelectableText(
                  'INITIAL_ROUTE=$initialRoute',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
