import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

/// ES: Registra el dispositivo para avisos y muestra los recibidos en primer plano.
/// EN: Registers the device for notifications and shows foreground messages.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String? _uid;
  String? _token;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      await _messaging.subscribeToTopic('all_users');
      _uid = FirebaseAuth.instance.currentUser?.uid;
      _token = await _messaging.getToken();
      await _storeToken();
    } catch (error) {
      debugPrint('[notifications] No se pudo inicializar FCM: $error');
    }

    FirebaseAuth.instance.authStateChanges().listen(
      (user) => unawaited(_handleAuthChange(user)),
      onError: (Object error) {
        debugPrint('[notifications] Error al observar la sesión: $error');
      },
    );
    _messaging.onTokenRefresh.listen(
      (token) {
        _token = token;
        unawaited(_storeToken());
      },
      onError: (Object error) {
        debugPrint('[notifications] Error al actualizar el token FCM: $error');
      },
    );
    FirebaseMessaging.onMessage.listen(
      _showForegroundMessage,
      onError: (Object error) {
        debugPrint('[notifications] Error al recibir un aviso: $error');
      },
    );
  }

  Future<void> _handleAuthChange(User? user) async {
    final nextUid = user?.uid;
    final previousUid = _uid;
    _uid = nextUid;
    if (previousUid != null && previousUid != nextUid) {
      try {
        await _messaging.deleteToken();
        _token = null;
      } catch (error) {
        debugPrint(
          '[notifications] No se pudo renovar el token al salir: $error',
        );
      }
    }
    try {
      _token ??= await _messaging.getToken();
      await _messaging.subscribeToTopic('all_users');
      await _storeToken();
    } catch (error) {
      debugPrint(
        '[notifications] No se pudo actualizar el dispositivo: $error',
      );
    }
  }

  Future<void> _storeToken() async {
    final uid = _uid;
    final token = _token;
    if (uid == null || token == null || token.isEmpty) return;

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .doc(_tokenDocumentId(token))
        .set({'token': token, 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> unregisterCurrentDevice() async {
    final uid = _uid ?? FirebaseAuth.instance.currentUser?.uid;
    final token = _token ?? await _messaging.getToken();
    if (uid != null && token != null && token.isNotEmpty) {
      try {
        await _firestore
            .collection('users')
            .doc(uid)
            .collection('devices')
            .doc(_tokenDocumentId(token))
            .delete();
      } catch (error) {
        debugPrint(
          '[notifications] No se pudo borrar el token del perfil: $error',
        );
      }
    }

    _uid = null;
    _token = null;
    try {
      await _messaging.deleteToken();
    } catch (_) {
      _uid = uid;
      _token = token;
      rethrow;
    }
  }

  String _tokenDocumentId(String token) =>
      base64Url.encode(utf8.encode(token)).replaceAll('=', '');

  void _showForegroundMessage(RemoteMessage message) {
    final title = message.notification?.title?.trim() ?? '';
    final body = message.notification?.body?.trim() ?? '';
    final content = [title, body].where((part) => part.isNotEmpty).join('\n');
    if (content.isEmpty) return;

    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(content)),
    );
  }
}
