import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PicoWebViewApp());
}

class PicoWebViewApp extends StatelessWidget {
  const PicoWebViewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PicoClaw',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const PicoHome(),
    );
  }
}

class PicoHome extends StatefulWidget {
  const PicoHome({super.key});

  @override
  State<PicoHome> createState() => _PicoHomeState();
}

class _PicoHomeState extends State<PicoHome> {
  static const _defaultUrl = 'http://192.168.77.1:18800';

  WebViewController? _controller;
  String _url = _defaultUrl;
  int _progress = 0;
  bool _loading = true;
  bool _hasError = false;
  bool _everLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('url');
    _initController(saved != null && saved.isNotEmpty ? saved : _defaultUrl);
  }

  void _initController(String url) {
    _everLoaded = false;
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => setState(() => _progress = p),
        onPageStarted: (_) => setState(() {
          _loading = true;
          _hasError = false;
        }),
        onPageFinished: (_) => setState(() {
          _loading = false;
          _everLoaded = true;
        }),
        onWebResourceError: (e) {
          if (_everLoaded) return; // 主页面已加载过，忽略子资源错误
          final mainHost = Uri.tryParse(_url)?.host ?? '';
          final errHost = Uri.tryParse(e.failingUrl)?.host ?? '';
          final fatal = <WebResourceErrorType>{
            WebResourceErrorType.hostLookup,
            WebResourceErrorType.connectTimeout,
            WebResourceErrorType.connectionFailed,
            WebResourceErrorType.timeout,
          }.contains(e.errorType);
          if (fatal && (errHost == mainHost || errHost.isEmpty)) {
            setState(() {
              _hasError = true;
              _loading = false;
            });
          }
        },
      ))
      ..loadRequest(Uri.parse(url));
    setState(() {
      _url = url;
      _controller = c;
    });
  }

  Future<void> _showUrlDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final ctrl = TextEditingController(text: _url);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('服务器地址'),
        content: SingleChildScrollView(
          child: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'http://192.168.77.1:18800',
              helperText: '填 IP:端口 或完整 URL',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              var u = ctrl.text.trim();
              if (u.isEmpty) return;
              if (!u.startsWith('http://') && !u.startsWith('https://')) {
                u = 'http://$u';
              }
              Navigator.pop(ctx, u);
            },
            child: const Text('连接'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) {
      await prefs.setString('url', result);
      _initController(result);
    }
  }

  Future<void> _handleBack() async {
    final c = _controller;
    if (c != null && await c.canGoBack()) {
      c.goBack();
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayUrl = _url.replaceFirst(RegExp(r'^https?://'), '');
    return PopScope<void>(
      canPop: false,
      onPopInvoked: (didPop) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            displayUrl,
            style: const TextStyle(fontSize: 15),
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: '刷新',
              onPressed: () => _controller?.reload(),
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: '设置地址',
              onPressed: _showUrlDialog,
            ),
          ],
        ),
        body: Stack(
          children: [
            if (_controller != null) WebViewWidget(controller: _controller!),
            if (_hasError)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off, size: 64, color: Colors.grey),
                      const SizedBox(height: 16),
                      Text(
                        '无法连接到 $_url',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '确认手机与 F50 在同一网络，且服务在运行',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: () => _controller?.reload(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('重试'),
                      ),
                      TextButton(
                        onPressed: _showUrlDialog,
                        child: const Text('修改地址'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_loading)
              LinearProgressIndicator(
                value: _progress == 0 ? null : _progress / 100.0,
                minHeight: 3,
              ),
          ],
        ),
      ),
    );
  }
}
