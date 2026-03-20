import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart'; // 1. Added Provider import
import 'firebase_options.dart';
import 'login_screen.dart';
import 'theme_provider.dart'; // 2. Added ThemeProvider import

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  // 3. Wrap the app in ChangeNotifierProvider
  runApp(
    ChangeNotifierProvider(
      create: (context) => ThemeProvider(),
      child: const ChatterLiteApp(),
    ),
  );
}

class ChatterLiteApp extends StatelessWidget {
  const ChatterLiteApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 4. Access the ThemeProvider here
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      title: 'ChatterLite',
      debugShowCheckedModeBanner: false,
      
      // 5. Configure the Theme Modes
      themeMode: themeProvider.themeMode, // This is the "brain" that switches the theme
      
      // Light Theme Settings
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue, brightness: Brightness.light),
        useMaterial3: true,
      ),
      
      // Dark Theme Settings
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      
      home: const LoginScreen(),
    );
  }
}