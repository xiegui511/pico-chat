import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// A single chat message shown in the UI.
class ChatMessage {
  final String id;
  final String content;
  final bool isUser;
  final bool isThought;
  final bool isToolCall;
  final DateTime time;

  ChatMessage({
    required this.id,
    required this.content,
    required this.isUser,
    this.isThought = false,
    this.isToolCall = false,
    DateTime? time,
  }) : time = time ?? DateTime.now();

  ChatMessage copyWith({String? content}) => ChatMessage(
        id: id,
        content: content ?? this.content,
        isUser: isUser,
        isThought: isThought,
        isToolCall: isToolCall,
        time: time,
      );
}

/// Connection state surfaced to the UI.
enum PicoStatus { disconnected, connecting, connected, error }

/// Pico WebSocket protocol client.
///
/// Wire format (server v0.3.1):
///   outbound message.send: {"type":"message.send","id":"..","session_id":"..","payload":{"content":".."}}
///   outbound ping:         {"type":"ping","id":".."}
///   inbound message.create/update: {"type":"..","id":"..","session_id":"..","payload":{"content":"..","kind":"thought|tool_calls"}}
///   inbound pong / error / typing.start|stop
class PicoClient {
  final String host;
  final int port;
  final String token;
  final String sessionId;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _pingTimer;

  final _statusController = StreamController<PicoStatus>.broadcast();
  final _messagesController = StreamController<ChatMessage>.broadcast();
  final _typingController = StreamController<bool>.broadcast();
  final _errorController = StreamController<String>.broadcast();

  Stream<PicoStatus> get status => _statusController.stream;
  Stream<ChatMessage> get messages => _messagesController.stream;
  Stream<bool> get typing => _typingController.stream;
  Stream<String> get errors => _errorController.stream;

  // Maps server message id -> our message id for streaming updates.
  final Map<String, String> _idMap = {};

  PicoStatus _currentStatus = PicoStatus.disconnected;
  PicoStatus get currentStatus => _currentStatus;

  PicoClient({
    required this.host,
    required this.port,
    required this.token,
    required this.sessionId,
  });

  Uri get uri => Uri(
        scheme: 'ws',
        host: host,
        port: port,
        path: '/pico/ws',
        queryParameters: {'session_id': sessionId},
      );

  void connect() {
    _setStatus(PicoStatus.connecting);
    try {
      // Auth via subprotocol "token.<token>" (verified against v0.3.1).
      _channel = WebSocketChannel.connect(
        uri,
        protocols: ['token.$token'],
      );
      _sub = _channel!.stream.listen(
        _onData,
        onError: (e) {
          _errorController.add('连接错误: $e');
          _setStatus(PicoStatus.error);
        },
        onDone: () {
          _setStatus(PicoStatus.disconnected);
        },
        cancelOnError: false,
      );
      _currentStatus = PicoStatus.connected;
      _statusController.add(PicoStatus.connected);
      _startPing();
    } catch (e) {
      _errorController.add('无法连接: $e');
      _setStatus(PicoStatus.error);
    }
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      sendRaw({'type': 'ping', 'id': 'ping-${DateTime.now().millisecondsSinceEpoch}'});
    });
  }

  void _onData(dynamic raw) {
    String text;
    if (raw is String) {
      text = raw;
    } else if (raw is List<int>) {
      text = utf8.decode(raw);
    } else {
      return;
    }
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final type = msg['type'] as String?;
    final payload = (msg['payload'] as Map?)?.cast<String, dynamic>() ?? {};
    final serverId = (msg['id'] as String?) ?? '';
    final content = (payload['content'] as String?) ?? '';
    final kind = (payload['kind'] as String?) ?? '';
    final thoughtLegacy = payload['thought'] == true;
    final isThought = kind == 'thought' || thoughtLegacy;
    final isToolCall = kind == 'tool_calls';

    switch (type) {
      case 'message.create':
      case 'message.update':
        final localId = _idMap.putIfAbsent(
          serverId,
          () => 'srv-${DateTime.now().millisecondsSinceEpoch}',
        );
        _messagesController.add(ChatMessage(
          id: localId,
          content: content,
          isUser: false,
          isThought: isThought,
          isToolCall: isToolCall,
        ));
        break;
      case 'typing.start':
        _typingController.add(true);
        break;
      case 'typing.stop':
        _typingController.add(false);
        break;
      case 'pong':
        break;
      case 'error':
        final code = payload['code'] ?? '';
        final message = payload['message'] ?? content;
        _errorController.add('服务端错误 [$code]: $message');
        break;
      default:
        break;
    }
  }

  void sendRaw(Map<String, dynamic> data) {
    if (_channel == null) return;
    _channel!.sink.add(jsonEncode(data));
  }

  /// Send a user text message.
  void sendMessage(String text) {
    if (text.trim().isEmpty) return;
    final id = 'u-${DateTime.now().millisecondsSinceEpoch}';
    _messagesController.add(ChatMessage(id: id, content: text, isUser: true));
    sendRaw({
      'type': 'message.send',
      'id': id,
      'session_id': sessionId,
      'payload': {'content': text},
    });
  }

  void _setStatus(PicoStatus s) {
    _currentStatus = s;
    _statusController.add(s);
  }

  void disconnect() {
    _pingTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
    _setStatus(PicoStatus.disconnected);
  }

  void dispose() {
    disconnect();
    _statusController.close();
    _messagesController.close();
    _typingController.close();
    _errorController.close();
  }
}
