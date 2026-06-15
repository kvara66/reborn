import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return android;
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBas48myWR2JBRVnl0-yi39m6PvzDLKcAE',
    appId: '1:891516022067:android:0c19e8416aadaaa016a246',
    messagingSenderId: '891516022067',
    projectId: 'samsoong-db1',
    storageBucket: 'samsoong-db1.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBas48myWR2JBRVnl0-yi39m6PvzDLKcAE',
    appId: '1:891516022067:ios:0c19e8416aadaaa016a246',
    messagingSenderId: '891516022067',
    projectId: 'samsoong-db1',
    storageBucket: 'samsoong-db1.firebasestorage.app',
  );
}
