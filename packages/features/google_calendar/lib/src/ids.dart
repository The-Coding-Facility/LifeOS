import 'dart:convert';

import 'package:lifeos_core/lifeos_core.dart';

const String _base32hex = '0123456789abcdefghijklmnopqrstuv';

/// Google-Event-ID eines in LifeOS angelegten Termins: base32hex (klein,
/// ohne Auffüllzeichen) der lokalen ID. Google erlaubt genau diese Zeichen.
/// Legen zwei Geräte denselben Termin an, ergibt das dieselbe ID.
String googleEventIdFor(String localId) {
  final bytes = utf8.encode(localId);
  final out = StringBuffer();
  var buffer = 0;
  var bits = 0;
  for (final byte in bytes) {
    buffer = (buffer << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out.write(_base32hex[(buffer >> (bits - 5)) & 31]);
      bits -= 5;
    }
    buffer &= (1 << bits) - 1;
  }
  if (bits > 0) out.write(_base32hex[(buffer << (5 - bits)) & 31]);
  return out.toString();
}

/// Umkehrung von [googleEventIdFor]. `null`, wenn [googleId] nicht aus
/// LifeOS stammt (oder eine Ausnahme-ID mit `_` ist).
String? localIdFromGoogleId(String googleId) {
  if (googleId.isEmpty || googleId.contains('_')) return null;
  final bytes = <int>[];
  var buffer = 0;
  var bits = 0;
  for (final char in googleId.codeUnits) {
    final value = _base32hex.indexOf(String.fromCharCode(char));
    if (value < 0) return null;
    buffer = (buffer << 5) | value;
    bits += 5;
    if (bits >= 8) {
      bytes.add((buffer >> (bits - 8)) & 255);
      bits -= 8;
      buffer &= (1 << bits) - 1;
    }
  }
  // Übrige Bits müssen null sein, sonst war es keine LifeOS-ID.
  if (buffer != 0) return null;
  try {
    final text = utf8.decode(bytes);
    return _uuid.hasMatch(text) ? text : null;
  } on FormatException {
    return null;
  }
}

final RegExp _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

/// Lokale ID eines aus Google übernommenen Termins. Jedes Gerät berechnet
/// dieselbe, deshalb entstehen beim Import auf zwei Geräten keine Duplikate.
String localEventIdFor(String calendarId, String googleId) =>
    Ids.deterministic('google_event', '$calendarId|$googleId');
