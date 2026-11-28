import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/system/announcements_service.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'license_service.dart';
import 'session_guard.dart';

class SocketService {
  SocketService._();
  static final instance = SocketService._();
  io.Socket? _socket;

  void connect(String baseUrl, String token) {
    disconnect();
    final s = io.io(
      baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableReconnection()
          .disableAutoConnect()
          .build(),
    );

    // لازم يتبعت مع كل reconnect
        s.onConnect((_) {
      debugPrint('SOCKET connected');
      s.emitWithAck('auth:join', {'token': token}, ack: (data) {
        debugPrint('SOCKET auth:join ack: $data');
        if (data is Map && data['logout'] == true) {
          SessionGuard.logoutLocally('revoked');
        }
      });
    });
    s.onConnectError((e) => debugPrint('SOCKET error: $e'));
    s.on('auth:logout', (p) {
      debugPrint('SOCKET auth:logout: $p');
      final deactivated = p is Map && p['deactivated'] == true;
      SessionGuard.logoutLocally(deactivated ? 'deactivated' : 'revoked');
    });
    s.on('license:update', (_) => LicenseService.instance.check(force: true));
    s.on('announcements:update', (_) => AnnouncementsService.instance.load());

    s.connect();
    _socket = s;
  }

  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }
}
