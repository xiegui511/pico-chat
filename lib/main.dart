import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pico_client.dart';

void main() => runApp(const PicoApp());

class PicoApp extends StatelessWidget {
  const PicoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pico Chat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B6EF5)),
        useMaterial3: true,
      ),
      home: const ConfigScreen(),
    );
  }
}

/// First-run / settings screen for connection parameters.
class ConfigScreen extends StatefulWidget {
  const ConfigScreen({super.key});

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  final _hostCtrl = TextEditingController(text: '192.168.77.1');
  final _portCtrl = TextEditingController(text: '18790');
  final _tokenCtrl = TextEditingController();
  final _sessionCtrl = TextEditingController();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _hostCtrl.text = prefs.getString('host') ?? '192.168.77.1';
      _portCtrl.text = prefs.getString('port') ?? '18790';
      _tokenCtrl.text = prefs.getString('token') ?? '';
      _sessionCtrl.text = prefs.getString('session') ?? '';
      _loaded = true;
    });
  }

  Future<void> _saveAndGo() async {
    final host = _hostCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 18790;
    final token = _tokenCtrl.text.trim();
    String session = _sessionCtrl.text.trim();
    if (host.isEmpty || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写服务器地址和 token')),
      );
      return;
    }
    if (session.isEmpty) {
      session = DateTime.now().millisecondsSinceEpoch.toString();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('host', host);
    await prefs.setString('port', port.toString());
    await prefs.setString('token', token);
    await prefs.setString('session', session);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          host: host,
          port: port,
          token: token,
          sessionId: session,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pico Chat — 连接设置')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '连接到 PicoClaw 网关的 Pico 通道。\n局域网默认 ws://192.168.77.1:18790/pico/ws',
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _hostCtrl,
                    decoration: const InputDecoration(
                      labelText: '服务器地址 (host)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.dns),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _portCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '端口 (port)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.numbers),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _tokenCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Pico token (.security.yml)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.key),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _sessionCtrl,
                    decoration: const InputDecoration(
                      labelText: '会话 ID (留空自动生成)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.chat_bubble_outline),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _saveAndGo,
                    icon: const Icon(Icons.connect_without_contact),
                    label: const Text('连接并聊天'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        '提示：token 在服务端 /root/.picoclaw/.security.yml '
                        '的 pico.settings.token。连续会话填同一个会话 ID 即可续聊。',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Main chat screen.
class ChatScreen extends StatefulWidget {
  final String host;
  final int port;
  final String token;
  final String sessionId;

  const ChatScreen({
    super.key,
    required this.host,
    required this.port,
    required this.token,
    required this.sessionId,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final PicoClient _client;
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<ChatMessage> _messages = [];
  PicoStatus _status = PicoStatus.disconnected;
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _client = PicoClient(
      host: widget.host,
      port: widget.port,
      token: widget.token,
      sessionId: widget.sessionId,
    );
    _client.status.listen((s) => mounted ? setState(() => _status = s) : null);
    _client.messages.listen((m) {
      if (!mounted) return;
      setState(() {
        final idx = _messages.indexWhere((x) => x.id == m.id);
        if (idx >= 0) {
          // Streaming update: replace content in place.
          _messages[idx] = m;
        } else {
          _messages.add(m);
        }
      });
      _scrollToBottom();
    });
    _client.typing.listen((t) => mounted ? setState(() => _typing = t) : null);
    _client.errors.listen((e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e)));
      }
    });
    _client.connect();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send() {
    final text = _inputCtrl.text;
    if (text.trim().isEmpty) return;
    _client.sendMessage(text);
    _inputCtrl.clear();
    _scrollToBottom();
  }

  @override
  void dispose() {
    _client.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Color _statusColor() {
    switch (_status) {
      case PicoStatus.connected:
        return Colors.green;
      case PicoStatus.connecting:
        return Colors.orange;
      case PicoStatus.error:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _statusText() {
    switch (_status) {
      case PicoStatus.connected:
        return '已连接';
      case PicoStatus.connecting:
        return '连接中…';
      case PicoStatus.error:
        return '连接错误';
      default:
        return '未连接';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pico Chat'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _statusColor(),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(_statusText(), style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length + (_typing ? 1 : 0),
              itemBuilder: (context, index) {
                if (_typing && index == _messages.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 10),
                      Text('思考中…', style: TextStyle(color: Colors.grey)),
                    ]),
                  );
                }
                return _buildMessage(_messages[index]);
              },
            ),
          ),
          if (_status != PicoStatus.connected)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: OutlinedButton.icon(
                onPressed: () => _client.connect(),
                icon: const Icon(Icons.refresh),
                label: const Text('重新连接'),
              ),
            ),
          const Divider(height: 1),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      maxLines: null,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: '输入消息…',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _send,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(ChatMessage m) {
    final isUser = m.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? Theme.of(context).colorScheme.primaryContainer
              : (m.isThought
                  ? Colors.grey.shade200
                  : Theme.of(context).colorScheme.surfaceContainerHighest),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.isThought || m.isToolCall)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  m.isToolCall ? '🔧 工具调用' : '💭 思考',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.grey,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            Text(m.content),
          ],
        ),
      ),
    );
  }
}
