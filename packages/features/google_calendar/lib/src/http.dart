import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Antwort eines HTTP-Aufrufs an Google.
class GoogleResponse {
  const GoogleResponse(this.status, this.body, {this.headers = const {}});

  final int status;
  final String body;
  final Map<String, String> headers;

  bool get ok => status >= 200 && status < 300;

  /// Antwort als JSON-Objekt; leer, wenn es keins ist.
  Map<String, Object?> get json {
    if (body.isEmpty) return const {};
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, Object?>.from(decoded) : const {};
    } on FormatException {
      return const {};
    }
  }
}

/// Google ist nicht erreichbar (kein Internet, Zeitüberschreitung).
class GoogleNetworkException implements Exception {
  const GoogleNetworkException(this.cause);

  final Object cause;

  @override
  String toString() => 'Google ist nicht erreichbar. Besteht eine Internetverbindung?';
}

/// Schnittstelle für HTTP-Aufrufe, damit Tests ohne Netz laufen.
abstract interface class GoogleHttp {
  Future<GoogleResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
  });
}

/// Echte Aufrufe über `dart:io`.
class IoGoogleHttp implements GoogleHttp {
  IoGoogleHttp({Duration timeout = const Duration(seconds: 30)})
      : _timeout = timeout,
        _client = HttpClient()..connectionTimeout = timeout;

  final Duration _timeout;
  final HttpClient _client;

  @override
  Future<GoogleResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    try {
      final request = await _client.openUrl(method, url).timeout(_timeout);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      if (body != null) {
        final bytes = utf8.encode(body);
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(_timeout);
      final text = await response.transform(utf8.decoder).join().timeout(_timeout);
      final responseHeaders = <String, String>{};
      response.headers.forEach((name, values) => responseHeaders[name.toLowerCase()] = values.join(','));
      return GoogleResponse(response.statusCode, text, headers: responseHeaders);
    } on SocketException catch (error) {
      throw GoogleNetworkException(error);
    } on TimeoutException catch (error) {
      throw GoogleNetworkException(error);
    } on HandshakeException catch (error) {
      throw GoogleNetworkException(error);
    } on HttpException catch (error) {
      throw GoogleNetworkException(error);
    }
  }

  void close() => _client.close(force: true);
}
