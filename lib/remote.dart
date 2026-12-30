import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

const _ir = MethodChannel('ir');

Future<bool> hasIr() async {
  if (!Platform.isAndroid) return false;
  return await _ir.invokeMethod<bool>('has') ?? false;
}

/// Microsecond on/off pattern for one command.
List<int> irPattern(String proto, int addr, int cmd) {
  if (proto == 'sony') {
    final f = <int>[2400, 600];
    for (var i = 0; i < 12; i++) {
      final bit = i < 7 ? (cmd >> i) & 1 : (addr >> (i - 7)) & 1;
      f.addAll([bit == 1 ? 1200 : 600, 600]);
    }
    final used = f.fold(0, (a, b) => a + b);
    f[f.length - 1] += 45000 - used;
    return [...f, ...f, ...f];
  }
  final sam = proto == 'samsung';
  final p = <int>[sam ? 4500 : 9000, 4500];
  for (final byte in [addr, sam ? addr : addr ^ 0xFF, cmd, cmd ^ 0xFF]) {
    for (var i = 0; i < 8; i++) {
      p.addAll([560, (byte >> i) & 1 == 1 ? 1690 : 560]);
    }
  }
  return p..add(560);
}

Future<void> sendIr(Map profile, String key) async {
  final cmd = (profile['keys'] as Map)[key];
  if (cmd == null) throw 'unsupported';
  await _ir.invokeMethod('send', {
    'freq': profile['proto'] == 'sony' ? 40000 : 38000,
    'pattern': irPattern(profile['proto'], profile['addr'], cmd),
  });
}

class Tv {
  Tv(this.type, this.host, [this.token]);
  final String type, host; // type: roku | samsung | lg
  String? token;
  WebSocket? _ws;

  Map toJson() => {'type': type, 'host': host, 'token': token};

  static const _roku = {'power': 'Power', 'volUp': 'VolumeUp', 'volDown': 'VolumeDown', 'mute': 'VolumeMute',
    'chUp': 'ChannelUp', 'chDown': 'ChannelDown', 'menu': 'Info', 'up': 'Up', 'down': 'Down', 'left': 'Left',
    'right': 'Right', 'ok': 'Select', 'back': 'Back', 'home': 'Home', 'play': 'Play'};
  static const _sam = {'power': 'KEY_POWER', 'volUp': 'KEY_VOLUP', 'volDown': 'KEY_VOLDOWN', 'mute': 'KEY_MUTE',
    'chUp': 'KEY_CHUP', 'chDown': 'KEY_CHDOWN', 'menu': 'KEY_MENU', 'up': 'KEY_UP', 'down': 'KEY_DOWN',
    'left': 'KEY_LEFT', 'right': 'KEY_RIGHT', 'ok': 'KEY_ENTER', 'back': 'KEY_RETURN', 'home': 'KEY_HOME',
    'play': 'KEY_PLAY'};

  Future<void> _rokuPost(String path) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await c.postUrl(Uri.parse('http://$host:8060/$path'));
      final res = await req.close().timeout(const Duration(seconds: 3));
      await res.drain();
      if (res.statusCode >= 300) throw 'HTTP ${res.statusCode}';
    } finally {
      c.close();
    }
  }

  /// Opens (or reuses) the Samsung socket. The TV asks the user to allow it once.
  Future<WebSocket> _socket() async {
    if (_ws != null && _ws!.readyState == WebSocket.open) return _ws!;
    final name = base64Encode(utf8.encode('TV Remote'));
    // Samsung TVs use a self-signed certificate; accept it for this host only.
    final client = HttpClient()..badCertificateCallback = (_, h, __) => h == host;
    final ws = await WebSocket.connect(
      'wss://$host:8002/api/v2/channels/samsung.remote.control?name=$name${token == null ? '' : '&token=$token'}',
      customClient: client,
    ).timeout(const Duration(seconds: 8));
    final ready = Completer<void>();
    ws.listen((m) {
      final d = jsonDecode(m as String);
      if (d['event'] == 'ms.channel.connect') {
        token = d['data']?['token']?.toString() ?? token;
        if (!ready.isCompleted) ready.complete();
      } else if (d['event'] == 'ms.channel.unauthorized' && !ready.isCompleted) {
        ready.completeError('unauthorized');
      }
    }, onDone: () {
      _ws = null;
      if (!ready.isCompleted) ready.completeError('closed');
    });
    await ready.future.timeout(const Duration(seconds: 30));
    return _ws = ws;
  }

  Future<void> _samSend(Map params) async =>
      (await _socket()).add(jsonEncode({'method': 'ms.remote.control', 'params': params}));

  static const _lg = {'volUp': 'VOLUMEUP', 'volDown': 'VOLUMEDOWN', 'mute': 'MUTE', 'chUp': 'CHANNELUP',
    'chDown': 'CHANNELDOWN', 'menu': 'MENU', 'up': 'UP', 'down': 'DOWN', 'left': 'LEFT', 'right': 'RIGHT',
    'ok': 'ENTER', 'back': 'BACK', 'home': 'HOME', 'play': 'PLAY'};
  WebSocket? _pointer;

  Future<WebSocket> _open(String url) {
    final client = HttpClient()..badCertificateCallback = (_, h, __) => h == host;
    return WebSocket.connect(url, customClient: client).timeout(const Duration(seconds: 5));
  }

  /// webOS pairing: the TV shows a prompt once, then returns a client key.
  Future<WebSocket> _lgSocket() async {
    if (_ws != null && _ws!.readyState == WebSocket.open) return _ws!;
    _pointer = null;
    WebSocket ws;
    try {
      ws = await _open('wss://$host:3001');
    } catch (_) {
      ws = await _open('ws://$host:3000');
    }
    final ready = Completer<void>(), pointer = Completer<String>();
    ws.listen((m) {
      final d = jsonDecode(m as String);
      if (d['type'] == 'registered') {
        token = d['payload']['client-key'];
        if (!ready.isCompleted) ready.complete();
      } else if (d['type'] == 'error' && !ready.isCompleted) {
        ready.completeError(d['error'] ?? 'refused');
      } else if (d['id'] == 'ptr' && !pointer.isCompleted) {
        final path = d['payload']?['socketPath'];
        path == null ? pointer.completeError('no input socket') : pointer.complete(path);
      }
    }, onDone: () {
      _ws = null;
      if (!ready.isCompleted) ready.completeError('closed');
    });
    ws.add(jsonEncode({'type': 'register', 'id': 'reg', 'payload': {
      'pairingType': 'PROMPT', if (token != null) 'client-key': token,
      'manifest': {'permissions': ['CONTROL_AUDIO', 'CONTROL_POWER', 'CONTROL_INPUT_TV', 'CONTROL_INPUT_TEXT',
        'CONTROL_MOUSE_AND_KEYBOARD', 'CONTROL_INPUT_MEDIA_PLAYBACK']},
    }}));
    await ready.future.timeout(const Duration(seconds: 30));
    ws.add(jsonEncode({'type': 'request', 'id': 'ptr', 'uri': 'ssap://com.webos.service.networkinput/getPointerInputSocket'}));
    _pointer = await _open(await pointer.future.timeout(const Duration(seconds: 5)));
    return _ws = ws;
  }

  Future<void> _lgRequest(String uri, [Map? payload]) async => (await _lgSocket())
      .add(jsonEncode({'type': 'request', 'id': 'cmd', 'uri': 'ssap://$uri', if (payload != null) 'payload': payload}));

  Future<void> _lgKey(String k) async {
    if (k == 'power') return _lgRequest('system/turnOff');
    await _lgSocket();
    _pointer!.add('type:button\nname:${_lg[k] ?? k}\n\n');
  }

  Future<void> key(String k) {
    final digit = int.tryParse(k) != null;
    if (digit && type == 'roku') return _rokuPost('keypress/Lit_$k');
    if (digit && type == 'samsung') return _samSend({'Cmd': 'Click', 'DataOfCmd': 'KEY_$k', 'Option': 'false', 'TypeOfRemote': 'SendRemoteKey'});
    return type == 'lg'
      ? _lgKey(k)
      : type == 'roku'
      ? _rokuPost('keypress/${_roku[k]}')
      : _samSend({'Cmd': 'Click', 'DataOfCmd': _sam[k], 'Option': 'false', 'TypeOfRemote': 'SendRemoteKey'});
  }

  Future<void> text(String s) async {
    if (type == 'lg') return _lgRequest('com.webos.service.ime/insertText', {'text': s, 'replace': 0});
    if (type == 'samsung') {
      return _samSend({'Cmd': base64Encode(utf8.encode(s)), 'DataOfCmd': 'base64', 'TypeOfRemote': 'SendInputString'});
    }
    for (final r in s.runes) {
      await _rokuPost('keypress/Lit_${Uri.encodeComponent(String.fromCharCode(r))}');
    }
  }
}

/// SSDP search on the local network. Returns only TVs that actually answer.
Future<List<Tv>> discover() async {
  final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  final found = <String, Tv>{};
  sock.listen((e) {
    final d = e == RawSocketEvent.read ? sock.receive() : null;
    if (d == null) return;
    final body = utf8.decode(d.data, allowMalformed: true).toLowerCase();
    final type = body.contains('webos') ? 'lg' : body.contains('roku') ? 'roku' : body.contains('samsung') ? 'samsung' : null;
    if (type != null) found[d.address.address] = Tv(type, d.address.address);
  });
  for (final st in ['roku:ecp', 'urn:lge-com:service:webos-second-screen:1', 'urn:samsung.com:device:RemoteControlReceiver:1']) {
    sock.send(utf8.encode('M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 2\r\nST: $st\r\n\r\n'),
        InternetAddress('239.255.255.250'), 1900);
  }
  await Future.delayed(const Duration(seconds: 3));
  sock.close();
  return found.values.toList();
}
