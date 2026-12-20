import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_js_runtime/flutter_js_runtime.dart';
import 'package:http/http.dart' as http;

/// Runs LX Music custom-source scripts (e.g. 六合源/聚合源) in a JS
/// runtime and asks them for a playable URL via the `musicUrl`
/// action, mirroring the host API LX Music provides:
/// `lx.on('request', handler)`, `lx.send('inited', ...)`,
/// `lx.request(url, options, callback)`, `lx.utils.buffer`.
class LxSourceRunner {
  static final Map<String, String> _scriptCache = {};

  static Future<String?> resolve({
    required String scriptUrl,
    required int songId,
    required String name,
    required String artist,
    required int durationSeconds,
    required String qualityType,
  }) async {
    String script;
    try {
      script = _scriptCache[scriptUrl] ??
          (await http
                  .get(Uri.parse(scriptUrl))
                  .timeout(const Duration(seconds: 20)))
              .body;
      _scriptCache[scriptUrl] = script;
    } catch (e) {
      debugPrint('[LX] fetch script failed: $e');
      return null;
    }

    final runtime = getJavascriptRuntime(xhr: false);
    try {
      runtime.onMessage('lxRequest', (dynamic args) async {
        final req = args is String ? jsonDecode(args) : args;
        final url = req['url'] as String;
        final method = (req['method'] as String? ?? 'GET').toUpperCase();
        final headers = <String, String>{};
        final rawHeaders = req['headers'];
        if (rawHeaders is Map) {
          rawHeaders.forEach((k, v) => headers['$k'] = '$v');
        }
        final body = req['body'];
        try {
          final uri = Uri.parse(url);
          final resp = method == 'POST'
              ? await http
                  .post(uri,
                      headers: headers,
                      body: body is String ? body : jsonEncode(body))
                  .timeout(const Duration(seconds: 15))
              : await http
                  .get(uri, headers: headers)
                  .timeout(const Duration(seconds: 15));
          dynamic parsed;
          try {
            parsed = jsonDecode(resp.body);
          } catch (_) {
            parsed = resp.body;
          }
          return {
            'statusCode': resp.statusCode,
            'headers': resp.headers,
            'body': parsed,
          };
        } catch (e) {
          return {'statusCode': 0, 'headers': {}, 'body': null, 'error': '$e'};
        }
      });

      runtime.evaluate(_prelude);
      final loaded = runtime.evaluate(script);
      if (loaded.isError) {
        debugPrint('[LX] script error: ${loaded.stringResult}');
        return null;
      }

      final interval =
          '${(durationSeconds ~/ 60).toString().padLeft(2, '0')}:${(durationSeconds % 60).toString().padLeft(2, '0')}';
      final payload = jsonEncode({
        'source': 'wy',
        'action': 'musicUrl',
        'info': {
          'type': qualityType,
          'musicInfo': {
            'name': name,
            'singer': artist,
            'source': 'wy',
            'songmid': songId,
            'interval': interval,
            'albumName': '',
            'types': [],
            '_types': {},
          },
        },
      });
      final pending = await runtime.evaluateAsync('__lxCall($payload)');
      runtime.executePendingJob();
      final result = await runtime
          .handlePromise(pending)
          .timeout(const Duration(seconds: 25));
      if (result.isError) {
        debugPrint('[LX] call error: ${result.stringResult}');
        return null;
      }
      final text = result.stringResult.trim();
      debugPrint('[LX] result host=${Uri.tryParse(text)?.host} len=${text.length}');
      if (text.isEmpty || text == 'null' || text == 'undefined') return null;
      // Handler may return a URL string or {url: ...}.
      if (text.startsWith('http')) return text;
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map && decoded['url'] is String) {
          return decoded['url'] as String;
        }
      } catch (_) {}
      return null;
    } catch (e) {
      debugPrint('[LX] resolve failed: $e');
      return null;
    } finally {
      runtime.dispose();
    }
  }

  static const _prelude = r'''
var __lxHandler = null;
var __lxInited = null;
function __lxBytesToString(bytes, encoding) {
  encoding = (encoding || 'utf8').toLowerCase();
  if (encoding === 'base64') {
    var bin = '';
    for (var i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin);
  }
  if (encoding === 'hex') {
    return bytes.map(function(b){ return b.toString(16).padStart(2,'0'); }).join('');
  }
  return decodeURIComponent(escape(String.fromCharCode.apply(null, bytes)));
}
function __lxStringToBytes(str, encoding) {
  encoding = (encoding || 'utf8').toLowerCase();
  var bin;
  if (encoding === 'base64') bin = atob(str);
  else if (encoding === 'hex') {
    var out = [];
    for (var i = 0; i < str.length; i += 2) out.push(parseInt(str.substr(i,2),16));
    return out;
  } else bin = unescape(encodeURIComponent(str));
  var bytes = [];
  for (var j = 0; j < bin.length; j++) bytes.push(bin.charCodeAt(j));
  return bytes;
}
function __lxBuffer(bytes) {
  return {
    _bytes: bytes,
    length: bytes.length,
    toString: function(encoding) { return __lxBytesToString(bytes, encoding); },
  };
}
globalThis.lx = {
  EVENT_NAMES: { request: 'request', inited: 'inited', updateAlert: 'updateAlert' },
  on: function(name, handler) { if (name === 'request') __lxHandler = handler; },
  send: function(name, payload) { if (name === 'inited') __lxInited = payload; },
  request: function(url, options, callback) {
    if (typeof options === 'function') { callback = options; options = {}; }
    options = options || {};
    var body = options.body != null ? options.body : options.data;
    sendMessage('lxRequest', JSON.stringify({
      url: url,
      method: options.method || 'GET',
      headers: options.headers || {},
      body: body != null ? body : null,
    })).then(function(resp) {
      if (resp && resp.error) callback(new Error(resp.error), null, null);
      else callback(null, resp, resp ? resp.body : null);
    }).catch(function(e) { callback(e, null, null); });
  },
  utils: {
    buffer: {
      from: function(data, encoding) {
        if (typeof data === 'string') return __lxBuffer(__lxStringToBytes(data, encoding));
        if (data && data._bytes) return __lxBuffer(data._bytes);
        return __lxBuffer(Array.prototype.slice.call(data || []));
      },
      to: function(buf, encoding) {
        var bytes = buf && buf._bytes ? buf._bytes : Array.prototype.slice.call(buf || []);
        return __lxBytesToString(bytes, encoding);
      },
    },
    crypto: {},
  },
  currentScriptInfo: { name: 'custom', version: '1.0.0', rawScript: '' },
};
function __lxCall(payload) {
  if (!__lxHandler) return Promise.reject(new Error('no handler'));
  return Promise.resolve(__lxHandler(payload)).then(function(r) {
    return typeof r === 'string' ? r : JSON.stringify(r);
  });
}
''';
}
