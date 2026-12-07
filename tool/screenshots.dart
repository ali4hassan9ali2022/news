// Takes README screenshots of the web build in headless Chrome.
//
// Usage (from the project root):
//   flutter build web --release
//   dart run tool/screenshots.dart
//
// Output: docs/screenshots/<name>.png
//
// The script serves build/web locally, opens it in headless Chrome at a
// 390x844 phone size and drives it with the Chrome DevTools Protocol.
// It finds buttons and texts through Flutter's accessibility tree, so no
// app code is touched. The news comes live from NewsAPI, so the pictures
// change every time you run it.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

// ---------------------------------------------------------------------------
// App steps: what to open and when to take each screenshot.
// ---------------------------------------------------------------------------

/// Where the PNG files go.
const _outPath = 'docs/screenshots';

/// Each variant is one fresh run of the app. [storage] is put in
/// localStorage before the app starts (SharedPreferences keys start with
/// `flutter.`). [prefix] goes in front of every file name.
const _variants = <({String prefix, Map<String, Object> storage})>[
  (prefix: '', storage: {'flutter.isDark': false}),
  (prefix: 'dark_', storage: {'flutter.isDark': true}),
];

/// Taps bottom bar item [i] (0 = business ... 3 = health).
Future<void> _tab(_Page page, int i) =>
    page.tapAt(_width * (i + 0.5) / 4, _height - 28);

Future<void> _steps(_Page page) async {
  await page.waitForText('Business');
  await page.sleep(6000); // news + pictures
  await page.shot('business');
  if (page.variant == 'dark_') return;

  await _tab(page, 1);
  await page.waitForText('Sports');
  await page.sleep(4000);
  await page.shot('sports');

  await _tab(page, 2);
  await page.waitForText('Science');
  await page.sleep(4000);
  await page.shot('science');

  // Search icon in the app bar (left of the theme button).
  await page.tapAt(_width - 8 - 48 - 24, 28);
  await page.tapField();
  await page.type('technology');
  await page.sleep(6000);
  await page.shot('search');
}

// ---------------------------------------------------------------------------
// Engine: the same in every project, you normally do not need to edit it.
// ---------------------------------------------------------------------------

const _width = 390;
const _height = 844;
const _scale = 2;
const _httpPort = 8089;
const _devtoolsPort = 9333;

const _chromePaths = [
  r'C:\Program Files\Google\Chrome\Application\chrome.exe',
  r'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/usr/bin/google-chrome',
];

Future<void> main() async {
  final webDir = Directory('build/web');
  if (!webDir.existsSync()) {
    stderr.writeln('build/web not found. Run: flutter build web --release');
    exit(1);
  }
  final outDir = Directory(_outPath)..createSync(recursive: true);
  for (final old in outDir.listSync()) {
    if (old.path.contains('_failed')) old.deleteSync();
  }
  final server = await _serve(webDir);

  try {
    for (final variant in _variants) {
      stdout.writeln('== ${variant.prefix.isEmpty ? 'default' : variant.prefix}');
      await _run(variant.prefix, variant.storage, outDir);
    }
  } finally {
    await server.close(force: true);
  }
  stdout.writeln('Done: ${outDir.path}');
}

Future<void> _run(
  String prefix,
  Map<String, Object> storage,
  Directory outDir,
) async {
  final profile = Directory.systemTemp.createTempSync('shots_chrome_');
  final chrome = await Process.start(_findChrome(), [
    '--headless=new',
    '--remote-debugging-port=$_devtoolsPort',
    '--user-data-dir=${profile.path}',
    '--no-first-run',
    '--hide-scrollbars',
    // Throwaway profile: lets CanvasKit load images from other sites.
    '--disable-web-security',
    '--window-size=$_width,$_height',
    'about:blank',
  ]);

  try {
    final cdp = await _Cdp.connect(_devtoolsPort);
    await cdp.send('Page.enable');
    await cdp.send('Emulation.setDeviceMetricsOverride', {
      'width': _width,
      'height': _height,
      'deviceScaleFactor': _scale,
      'mobile': true,
    });
    final setup = StringBuffer('localStorage.clear();');
    storage.forEach((key, value) {
      setup.write(
        'localStorage.setItem(${jsonEncode(key)}, '
        '${jsonEncode(jsonEncode(value))});',
      );
    });
    await cdp.send('Page.addScriptToEvaluateOnNewDocument', {
      'source': setup.toString(),
    });

    await cdp.send('Page.navigate', {'url': 'http://localhost:$_httpPort/'});
    final page = _Page(cdp, outDir, prefix);
    await page._waitForFlutter();
    try {
      await _steps(page);
    } catch (_) {
      await page.shot('_failed'); // shows where the steps got stuck
      rethrow;
    }
    await cdp.close();
  } finally {
    chrome.kill();
    await chrome.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () => 0,
    );
    try {
      profile.deleteSync(recursive: true);
    } catch (_) {
      // Chrome may still hold files for a moment; temp dir is fine to leave.
    }
  }
}

/// What the steps above can do with the running app.
class _Page {
  _Page(this._cdp, this._outDir, this._prefix);

  final _Cdp _cdp;
  final Directory _outDir;
  final String _prefix;

  /// The prefix of the variant that is running ('' for the first one).
  String get variant => _prefix;

  Future<void> sleep(int ms) => _sleep(ms);

  Future<void> shot(String name) async {
    final result = await _cdp.send('Page.captureScreenshot', {
      'format': 'png',
    });
    final file = File('${_outDir.path}/$_prefix$name.png');
    file.writeAsBytesSync(base64Decode(result['data'] as String));
    stdout.writeln('  saved ${file.path}');
  }

  /// Waits until [text] is on screen (up to [seconds]).
  Future<void> waitForText(String text, {int seconds = 20}) async {
    for (var i = 0; i < seconds * 5; i++) {
      if (await _find(text) != null) return;
      await _sleep(200);
    }
    throw StateError('"$text" did not show up in $seconds seconds');
  }

  /// Taps the smallest element whose text or label contains [text].
  /// [index] picks another match when there are several (0 = first).
  Future<void> tapText(String text, {int index = 0}) async {
    await waitForText(text);
    final box = await _find(text, index: index);
    if (box == null) throw StateError('"$text" #$index not found');
    await tapAt(box.$1, box.$2);
  }

  Future<void> tapAt(num x, num y) async {
    for (final type in ['mouseMoved', 'mousePressed', 'mouseReleased']) {
      await _cdp.send('Input.dispatchMouseEvent', {
        'type': type,
        'x': x,
        'y': y,
        'button': type == 'mouseMoved' ? 'none' : 'left',
        'clickCount': type == 'mouseMoved' ? 0 : 1,
      });
      await _sleep(50);
    }
    await _sleep(400);
  }

  /// Taps text field number [index] on screen (0 = top one).
  Future<void> tapField({int index = 0}) async {
    for (var i = 0; i < 50; i++) {
      final value = await eval('''
        (() => {
          const boxes = Array.from(document.querySelectorAll(
              'flt-semantics input, flt-semantics textarea'))
            .map(e => e.getBoundingClientRect())
            .filter(r => r.width > 0 && r.height > 0)
            .sort((a, b) => a.top - b.top);
          const r = boxes[$index];
          return r ? [r.left + r.width / 2, r.top + r.height / 2] : null;
        })()
      ''');
      if (value is List) {
        await tapAt(value[0] as num, value[1] as num);
        return;
      }
      await _sleep(200);
    }
    throw StateError('Text field #$index not found');
  }

  /// Types into the focused text field.
  Future<void> type(String text) async {
    await _sleep(300);
    await _cdp.send('Input.insertText', {'text': text});
    await _sleep(300);
  }

  Future<void> pressEnter() async {
    for (final type in ['keyDown', 'keyUp']) {
      await _cdp.send('Input.dispatchKeyEvent', {
        'type': type,
        'key': 'Enter',
        'code': 'Enter',
        'windowsVirtualKeyCode': 13,
        if (type == 'keyDown') 'text': '\r',
      });
    }
    await _sleep(400);
  }

  /// Scrolls the content under ([x], [y]) by [dy] pixels (positive = down).
  Future<void> scroll(num dy, {num x = _width / 2, num y = _height / 2}) async {
    await _cdp.send('Input.dispatchMouseEvent', {
      'type': 'mouseWheel',
      'x': x,
      'y': y,
      'deltaX': 0,
      'deltaY': dy,
    });
    await _sleep(800);
  }

  /// Runs JavaScript in the page (for example to change localStorage).
  Future<Object?> eval(String js) async {
    final result = await _cdp.send('Runtime.evaluate', {
      'expression': js,
      'returnByValue': true,
    });
    return (result['result'] as Map)['value'];
  }

  Future<(num, num)?> _find(String text, {int index = 0}) async {
    final value = await eval('''
      (() => {
        const q = ${jsonEncode(text.toLowerCase())};
        const hits = [];
        for (const el of document.querySelectorAll('flt-semantics, flt-semantics *')) {
          const own = ((el.getAttribute('aria-label') || '') + ' ' +
              Array.from(el.childNodes).filter(n => n.nodeType === 3)
                  .map(n => n.textContent).join(' ')).toLowerCase();
          if (!own.includes(q)) continue;
          const r = el.getBoundingClientRect();
          if (r.width < 1 || r.height < 1) continue;
          if (r.bottom < 0 || r.top > innerHeight) continue;
          hits.push({x: r.left + r.width / 2, y: r.top + r.height / 2,
                     area: r.width * r.height});
        }
        // Keep the smallest box for each position, top to bottom.
        hits.sort((a, b) => a.area - b.area);
        const kept = [];
        for (const h of hits) {
          if (!kept.some(k => Math.abs(k.x - h.x) < 4 && Math.abs(k.y - h.y) < 4)) kept.push(h);
        }
        kept.sort((a, b) => a.y - b.y || a.x - b.x);
        const h = kept[$index];
        return h ? [h.x, h.y] : null;
      })()
    ''');
    if (value is! List) return null;
    return (value[0] as num, value[1] as num);
  }

  /// Waits for the first frame, then turns on the accessibility tree
  /// so texts and buttons can be found.
  Future<void> _waitForFlutter() async {
    for (var i = 0; i < 100; i++) {
      final ready = await eval(
        "!!document.querySelector('flt-semantics-placeholder')",
      );
      if (ready == true) {
        await eval(
          "document.querySelector('flt-semantics-placeholder').click()",
        );
        await _sleep(500);
        return;
      }
      await _sleep(200);
    }
    throw StateError('Flutter did not start in 20 seconds');
  }
}

Future<HttpServer> _serve(Directory root) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, _httpPort);
  server.listen((request) async {
    var path = Uri.decodeComponent(request.uri.path);
    if (path == '/' || path.isEmpty) path = '/index.html';
    final file = File('${root.path}$path');
    if (!file.existsSync() || path.contains('..')) {
      request.response.statusCode = HttpStatus.notFound;
    } else {
      request.response.headers.contentType = _contentType(path);
      await request.response.addStream(file.openRead());
    }
    await request.response.close();
  });
  return server;
}

ContentType _contentType(String path) {
  final ext = path.split('.').last;
  return switch (ext) {
    'html' => ContentType.html,
    'js' || 'mjs' => ContentType('application', 'javascript'),
    'json' => ContentType.json,
    'wasm' => ContentType('application', 'wasm'),
    'css' => ContentType('text', 'css'),
    'png' => ContentType('image', 'png'),
    'jpg' || 'jpeg' => ContentType('image', 'jpeg'),
    'svg' => ContentType('image', 'svg+xml'),
    'otf' => ContentType('font', 'otf'),
    'ttf' => ContentType('font', 'ttf'),
    _ => ContentType.binary,
  };
}

String _findChrome() {
  for (final path in _chromePaths) {
    if (File(path).existsSync()) return path;
  }
  throw StateError('Chrome not found. Add its path to _chromePaths.');
}

Future<void> _sleep(int ms) => Future.delayed(Duration(milliseconds: ms));

/// Tiny Chrome DevTools Protocol client over a WebSocket.
class _Cdp {
  _Cdp(this._socket) {
    _socket.listen((message) {
      final data = jsonDecode(message as String) as Map<String, dynamic>;
      final id = data['id'];
      if (id is int && _pending.containsKey(id)) {
        final completer = _pending.remove(id)!;
        if (data.containsKey('error')) {
          completer.completeError(StateError('${data['error']}'));
        } else {
          completer.complete(
            (data['result'] as Map?)?.cast<String, dynamic>() ?? {},
          );
        }
      }
    });
  }

  final WebSocket _socket;
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  var _nextId = 0;

  static Future<_Cdp> connect(int port) async {
    final client = HttpClient();
    for (var i = 0; i < 50; i++) {
      try {
        final request = await client.getUrl(
          Uri.parse('http://127.0.0.1:$port/json/list'),
        );
        final response = await request.close();
        final targets =
            jsonDecode(await response.transform(utf8.decoder).join()) as List;
        final page = targets.firstWhere((t) => t['type'] == 'page');
        client.close();
        return _Cdp(await WebSocket.connect(page['webSocketDebuggerUrl']));
      } catch (_) {
        await _sleep(200);
      }
    }
    throw StateError('Could not connect to Chrome DevTools');
  }

  Future<Map<String, dynamic>> send(
    String method, [
    Map<String, dynamic> params = const {},
  ]) {
    final id = ++_nextId;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _socket.add(jsonEncode({'id': id, 'method': method, 'params': params}));
    return completer.future.timeout(const Duration(seconds: 20));
  }

  Future<void> close() => _socket.close();
}
