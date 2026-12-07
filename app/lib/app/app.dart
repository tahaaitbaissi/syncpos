import 'package:flutter/material.dart';

/// Root application widget.
///
/// The full navigation, authentication and sale flow arrive in later tasks.
class SyncPosApp extends StatelessWidget {
  const SyncPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SyncPOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E40AF)),
        useMaterial3: true,
      ),
      home: const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.point_of_sale, size: 64),
              SizedBox(height: 16),
              Text('SyncPOS', style: TextStyle(fontSize: 28)),
              SizedBox(height: 8),
              Text('Point de vente hors-ligne'),
            ],
          ),
        ),
      ),
    );
  }
}
