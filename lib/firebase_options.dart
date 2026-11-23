import 'package:firebase_core/firebase_core.dart';

/// Firebase configuration for platforms that cannot read a native config file.
///
/// Android continues to use android/app/google-services.json. Firebase web
/// configuration is public by design and identifies the Firebase project; data
/// access remains protected by Firebase Authentication and Firestore rules.
class DefaultFirebaseOptions {
  const DefaultFirebaseOptions._();

  static const web = FirebaseOptions(
    apiKey: 'AIzaSyDalhRO-0ZkE4s46pmRS5UlIek_9FrsXLw',
    appId: '1:306307819014:web:57e29b376605da7e4e0587',
    messagingSenderId: '306307819014',
    projectId: 'thaqwahive-17f56',
    authDomain: 'thaqwahive-17f56.firebaseapp.com',
    storageBucket: 'thaqwahive-17f56.firebasestorage.app',
  );
}
