import 'package:flutter/material.dart';
//import 'package:go_router/go_router.dart';
import 'package:trans_bridge/app/router.dart';
//import 'package:trans_bridge/views/home_view/home_view.dart';
import 'package:camera/camera.dart';
//import 'package:trans_bridge/app/router.dart';


// Kameraları global tanımlıyoruz
List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    debugPrint('Kamera başlatma hatası: $e');
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'TransBridge',
      routerConfig: AppRouter.router,
    );
  }
}
