import 'package:flutter/material.dart';

void main() {
  runApp(const CitasMotosApp());
}

class CitasMotosApp extends StatelessWidget {
  const CitasMotosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Citas Motos',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFCC0000)),
        useMaterial3: true,
      ),
      home: const Scaffold(
        body: Center(
          child: Text('Citas Motos v2'),
        ),
      ),
    );
  }
}
