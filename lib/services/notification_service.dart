import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/app_user.dart';

const _channel = AndroidNotificationChannel(
  'operations_updates',
  'Operations updates',
  description: 'Order, delivery, and daily-report updates.',
  importance: Importance.high,
);

const _webVapidKey = String.fromEnvironment('FCM_WEB_VAPID_KEY');

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

class NotificationService {
  NotificationService._();

  static final instance = NotificationService._();

  final _local = FlutterLocalNotificationsPlugin();
  Set<String> _topics = {};
  StreamSubscription<String>? _tokenRefresh;
  String? _tokenDocumentId;
  String? _configuredUid;
  bool _initialized = false;
  bool _permissionRequested = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    if (!kIsWeb) {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);
    }
    FirebaseMessaging.onMessage.listen((message) {
      if (!kIsWeb) _show(message);
    });
  }

  Future<void> configureFor(AppUser user) async {
    await initialize();
    if (_configuredUid == user.uid) return;
    _configuredUid = user.uid;
    if (!_permissionRequested) {
      _permissionRequested = true;
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
    }

    if (kIsWeb && _webVapidKey.isEmpty) return;
    final token = await FirebaseMessaging.instance.getToken(
      vapidKey: kIsWeb ? _webVapidKey : null,
    );
    if (token != null && token.isNotEmpty) {
      await _registerToken(user, token);
    }
    await _tokenRefresh?.cancel();
    _tokenRefresh = FirebaseMessaging.instance.onTokenRefresh.listen(
      (token) => _registerToken(user, token),
    );

    if (!kIsWeb) {
      final topics = <String>{
        'role_${_topic(user.role)}',
        'user_${_topic(user.uid)}',
        if (user.branchId.isNotEmpty) 'branch_${_topic(user.branchId)}',
      };
      for (final topic in _topics.difference(topics)) {
        await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
      }
      for (final topic in topics.difference(_topics)) {
        await FirebaseMessaging.instance.subscribeToTopic(topic);
      }
      _topics = topics;
    }
  }

  Future<void> _registerToken(AppUser user, String token) async {
    final id = base64Url.encode(utf8.encode(token)).replaceAll('=', '');
    final db = FirebaseFirestore.instance;
    if (_tokenDocumentId != null && _tokenDocumentId != id) {
      await db.collection('device_tokens').doc(_tokenDocumentId).delete();
    }
    await db.collection('device_tokens').doc(id).set({
      'uid': user.uid,
      'token': token,
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'active': true,
      'updated_at': FieldValue.serverTimestamp(),
    });
    _tokenDocumentId = id;
  }

  Future<void> clear() async {
    await _tokenRefresh?.cancel();
    _tokenRefresh = null;
    if (_tokenDocumentId != null) {
      await FirebaseFirestore.instance
          .collection('device_tokens')
          .doc(_tokenDocumentId)
          .delete();
    }
    for (final topic in _topics) {
      await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
    }
    _topics = {};
    _tokenDocumentId = null;
    _configuredUid = null;
    await FirebaseMessaging.instance.deleteToken();
  }

  Future<void> _show(RemoteMessage message) async {
    final notification = message.notification;
    await _local.show(
      id: message.messageId.hashCode,
      title: notification?.title ?? message.data['title'] ?? 'Thaqwa Hive',
      body:
          notification?.body ??
          message.data['body'] ??
          'You have a new update.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'operations_updates',
          'Operations updates',
          channelDescription: 'Order, delivery, and daily-report updates.',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: message.data['order_id'],
    );
  }

  String _topic(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_.~-]'), '_');
}
