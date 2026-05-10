import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    // نستخدم نفس الإعدادات لجميع المنصات لأنها تعمل بكفاءة بفضل التحديثات الجديدة لـ FlutterFire
    return const FirebaseOptions(
      apiKey: 'AIzaSyBEhHRKbFr4D-Bx9Vro_-7C2zZhN82rfdI',
      appId: '1:651186063076:web:9f36215043cbdd94190ef1',
      messagingSenderId: '651186063076',
      projectId: 'list-d4941',
      storageBucket: 'list-d4941.firebasestorage.app',
      measurementId: 'G-35S6YH5QJ4',
    );
  }
}
