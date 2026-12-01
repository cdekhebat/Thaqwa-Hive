import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';
import 'notification_service.dart';

class AuthService {
  AuthService(this._auth, this._db);

  static const adminEmail = 'cdekhebat@gmail.com';

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  Stream<User?> authChanges() => _auth.authStateChanges();
  Stream<AppUser?> watchProfile(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((doc) => doc.exists ? AppUser.fromMap(uid, doc.data()!) : null);

  Future<AppUser?> profile(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    final data = doc.data();
    if (data == null) return null;
    return AppUser.fromMap(uid, data);
  }

  Future<void> login(String email, String password) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signUp(
    String email,
    String password, {
    required String name,
    required String phone,
  }) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = result.user;
    if (user == null) return;
    final normalized = email.trim().toLowerCase();
    final isAdmin = normalized == adminEmail;
    try {
      await _db.collection('users').doc(user.uid).set({
        'email': normalized,
        'name': name.trim(),
        'role': isAdmin ? 'Owner' : 'SV',
        'branch_id': '',
        'driver_code': '',
        'phone': phone.trim(),
        'active': isAdmin,
        'created_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      try {
        await user.delete();
      } catch (_) {
        /* The account may require manual cleanup. */
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await NotificationService.instance.clear();
    } finally {
      await _auth.signOut();
    }
  }
}
