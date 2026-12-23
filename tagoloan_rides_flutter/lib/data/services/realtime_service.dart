import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'server_config.dart';

class WsEvent {
  const WsEvent({required this.type, this.payload});

  final String type;
  final dynamic payload;
}

class RealtimeService {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _intentionallyClosed = false;
  String? _baseUrl;
  String? _token;

  final _controller = StreamController<WsEvent>.broadcast();
  Stream<WsEvent> get events => _controller.stream;

  void connect({required String baseUrl, required String token}) {
    _baseUrl = baseUrl;
    _token = token;
    _intentionallyClosed = false;
    _open();
  }

  void _open() {
    _cleanupSocket();
    if (_disposed || _intentionallyClosed || _baseUrl == null || _token == null) {
      return;
    }
    try {
      final uri = ServerConfig.buildWebSocketUri(_baseUrl!, _token!);
      _channel = WebSocketChannel.connect(uri);
      _sub = _channel!.stream.listen(
        (raw) {
          if (raw is! String) return;
          try {
            final parsed = jsonDecode(raw);
            if (parsed is Map<String, dynamic> && parsed['type'] != null) {
              _controller.add(
                WsEvent(
                  type: parsed['type'].toString(),
                  payload: parsed['payload'],
                ),
              );
            }
          } catch (_) {
            // Ignore malformed messages
          }
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed || _intentionallyClosed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(milliseconds: 2500), _open);
  }

  void _cleanupSocket() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _channel = null;
  }

  void disconnect() {
    _intentionallyClosed = true;
    _cleanupSocket();
  }

  void dispose() {
    _disposed = true;
    disconnect();
    _controller.close();
  }
}
