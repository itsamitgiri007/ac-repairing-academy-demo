part of '../main.dart';

/// Backend address. Override per build when the domain changes:
///   flutter build apk --dart-define=API_BASE_URL=https://api.example.com
const apiBaseUrl =
    String.fromEnvironment('API_BASE_URL', defaultValue: 'https://api.rkhomeappliancestraininginstitute.com');

/// When true (default) the app only trusts the root CAs bundled in
/// assets/certs/api_roots.pem for the API (Let's Encrypt ISRG X1/X2 today), so
/// user-installed or proxy certificates cannot intercept traffic. If the API
/// moves behind a different CA (e.g. Cloudflare proxy), add that root to the
/// PEM file or build with --dart-define=API_PINNING=false while testing.
const _apiPinning = bool.fromEnvironment('API_PINNING', defaultValue: true);

class SessionUser {
  final String id, email, name, role;
  final String phone, city, state, experience;
  final bool onboarded, hasPassword, google;
  final String avatarUrl;
  const SessionUser(this.id, this.email, this.name, this.role,
      {this.phone = '',
      this.city = '',
      this.state = '',
      this.experience = '',
      this.onboarded = true,
      this.hasPassword = true,
      this.google = false,
      this.avatarUrl = ''});
  bool get isAdmin => role == 'admin';
  factory SessionUser.fromJson(AcademyData j) => SessionUser(
        '${j['id']}',
        '${j['email']}',
        '${j['name'] ?? ''}',
        '${j['role']}',
        phone: '${j['phone'] ?? ''}',
        city: '${j['city'] ?? ''}',
        state: '${j['state'] ?? ''}',
        experience: '${j['experience'] ?? ''}',
        onboarded: j['onboarded'] != false,
        hasPassword: j['hasPassword'] != false,
        google: j['google'] == true,
        avatarUrl: '${j['avatarUrl'] ?? ''}',
      );
}

/// Single entry point to the Go backend. Holds the session, refreshes the
/// short-lived access token transparently and persists only the refresh token.
class Api {
  Api._();
  static final instance = Api._();

  static const _storage = FlutterSecureStorage();
  static const _refreshKey = 'refresh_token';

  /// null = signed out. Listened to by [AcademySession].
  final session = ValueNotifier<SessionUser?>(null);

  /// Set when the backend says the account was deactivated.
  final inactive = ValueNotifier<bool>(false);

  /// Bumped after every admin write so course lists reload.
  final contentVersion = ValueNotifier<int>(0);

  String? _access;
  DateTime _accessExpiry = DateTime.fromMillisecondsSinceEpoch(0);
  String? _refresh;
  Future<bool>? _refreshing;
  HttpClient? _client;

  Future<HttpClient> _http() async {
    if (_client != null) return _client!;
    var context = SecurityContext.defaultContext;
    if (_apiPinning && apiBaseUrl.startsWith('https://')) {
      final pem = await rootBundle.load('assets/certs/api_roots.pem');
      context = SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificatesBytes(pem.buffer.asUint8List());
    }
    return _client = HttpClient(context: context)
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 30);
  }

  /// Restores a saved session at app start. Returns when the state is known.
  Future<void> restore() async {
    try {
      _refresh = await _storage.read(key: _refreshKey);
    } catch (_) {
      _refresh = null;
    }
    if (_refresh == null) return;
    try {
      await _refreshTokens();
    } on AcademyException catch (e) {
      // Offline: keep the stored token, the user can retry from the gate.
      if (e.diagnostic != 'offline') await _clear();
    }
  }

  /// [login] is an email address or a mobile number (the server accepts both).
  Future<void> login(String login, String password) async =>
      _adopt(await _send('POST', '/api/v1/auth/login',
          body: {'email': login, 'password': password}, auth: false));

  Future<void> register(String email, String password, String name, {String phone = ''}) async =>
      _adopt(await _send('POST', '/api/v1/auth/register',
          body: {'email': email, 'password': password, 'name': name, if (phone.isNotEmpty) 'phone': phone},
          auth: false));

  /// Emails a 6-digit code to set a new password (same answer for unknown emails).
  Future<void> forgotPassword(String email) async =>
      _send('POST', '/api/v1/auth/forgot', body: {'email': email}, auth: false);

  /// Sets a new password with the emailed code and signs in.
  Future<void> resetPassword(String email, String code, String password) async =>
      _adopt(await _send('POST', '/api/v1/auth/reset',
          body: {'email': email, 'code': code, 'newPassword': password}, auth: false));

  /// Signs in with a Google ID token (see profile.dart for the Google flow).
  Future<void> loginWithGoogle(String idToken) async => _adopt(await _send(
      'POST', '/api/v1/auth/google',
      body: {'idToken': idToken}, auth: false));

  /// Updates the profile (onboarding answers) and the cached session user.
  Future<void> updateMe(AcademyData fields) async {
    final out = await call('PATCH', '/api/v1/me', body: fields);
    session.value = SessionUser.fromJson(out['user'] as AcademyData);
  }

  /// Marks a lesson completed (or not). Returns {completedLessons, totalLessons}.
  Future<AcademyData> setProgress(String lessonId, bool completed) async {
    final out = await call('PUT', '/api/v1/lessons/$lessonId/progress', body: {'completed': completed});
    contentVersion.value++;
    return out;
  }

  /// Issues (or returns) the course completion certificate: {code, url, ...}.
  Future<AcademyData> certificate(String courseId) => call('POST', '/api/v1/courses/$courseId/certificate');

  Future<void> changePassword(String current, String next) async =>
      _adopt(await call('POST', '/api/v1/me/password',
          body: {'currentPassword': current, 'newPassword': next}));

  /// Permanently deletes the student's account, then forgets the session.
  /// Pass the password, or `confirm: 'DELETE'` for Google-only accounts.
  Future<void> deleteAccount({String password = '', String confirm = ''}) async {
    await call('DELETE', '/api/v1/me', body: {'password': password, 'confirm': confirm});
    await _clear();
  }

  Future<void> logout() async {
    final token = _refresh;
    await _clear();
    if (token != null) {
      try {
        await _send('POST', '/api/v1/auth/logout',
            body: {'refreshToken': token}, auth: false);
      } catch (_) {}
    }
  }

  Future<void> _adopt(AcademyData s) async {
    _access = s['accessToken'] as String;
    _accessExpiry = DateTime.fromMillisecondsSinceEpoch(s['accessExpiresAt'] as int);
    _refresh = s['refreshToken'] as String;
    await _storage.write(key: _refreshKey, value: _refresh);
    inactive.value = false;
    session.value = SessionUser.fromJson(s['user'] as AcademyData);
  }

  Future<void> _clear() async {
    _access = null;
    _refresh = null;
    try {
      await _storage.delete(key: _refreshKey);
    } catch (_) {}
    session.value = null;
  }

  Future<bool> _refreshTokens() => _refreshing ??= () async {
        try {
          final token = _refresh;
          if (token == null) return false;
          await _adopt(await _send('POST', '/api/v1/auth/refresh',
              body: {'refreshToken': token}, auth: false));
          return true;
        } on AcademyException catch (e) {
          if (e.diagnostic == 'offline') rethrow;
          await _clear();
          return false;
        } finally {
          _refreshing = null;
        }
      }();

  /// Unauthenticated GET (used by the update check before sign-in).
  Future<AcademyData> publicGet(String path) => _send('GET', path, auth: false);

  /// Unauthenticated POST (install ping).
  Future<AcademyData> publicPost(String path, Object body) =>
      _send('POST', path, body: body, auth: false);

  /// Authenticated JSON call. Refreshes the access token once on expiry.
  Future<AcademyData> call(String method, String path, {Object? body}) async {
    if (_access == null ||
        DateTime.now().isAfter(_accessExpiry.subtract(const Duration(seconds: 30)))) {
      if (!await _refreshTokens()) {
        throw const AcademyException('Your session has ended. Sign in again.');
      }
    }
    try {
      return await _send(method, path, body: body);
    } on _Unauthorized {
      if (!await _refreshTokens()) {
        throw const AcademyException('Your session has ended. Sign in again.');
      }
      return _send(method, path, body: body);
    }
  }

  Future<AcademyData> _send(String method, String path,
      {Object? body, bool auth = true}) async {
    final client = await _http();
    try {
      final req = await client.openUrl(method, Uri.parse('$apiBaseUrl$path'));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (auth && _access != null) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_access');
      }
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close().timeout(const Duration(seconds: 30));
      final text = await res.transform(utf8.decoder).join();
      AcademyData data = {};
      try {
        final decoded = jsonDecode(text);
        if (decoded is AcademyData) data = decoded;
      } on FormatException {/* gateway HTML */}
      if (res.statusCode >= 200 && res.statusCode < 300) return data;
      final err = data['error'] is AcademyData ? data['error'] as AcademyData : {};
      final code = '${err['code'] ?? ''}';
      if (res.statusCode == 401 && auth) throw const _Unauthorized();
      if (code == 'account_inactive') {
        inactive.value = true;
      }
      throw AcademyException(
          '${err['message'] ?? 'The academy service is unavailable. Try again shortly.'}',
          code.isEmpty ? 'HTTP ${res.statusCode}' : code);
    } on HandshakeException {
      throw const AcademyException(
          'Secure connection failed. Check the network (public Wi-Fi or a VPN can block it).',
          'tls');
    } on SocketException {
      throw const AcademyException(
          'No internet connection. Check your network and try again.', 'offline');
    } on TimeoutException {
      throw const AcademyException(
          'The academy service took too long to respond. Try again.', 'offline');
    } on HttpException {
      throw const AcademyException(
          'No internet connection. Check your network and try again.', 'offline');
    }
  }

  /// Uploads a local file straight to R2 through signed part URLs and returns
  /// the upload id to attach to a lesson / note / course / release / message.
  /// [kind]: video | pdf | image | apk (admins) or attachment (anyone).
  Future<String> upload(File file, String kind, String contentType,
      {void Function(double progress)? onProgress,
      bool Function()? cancelled}) async {
    final size = await file.length();
    final base = session.value?.isAdmin == true ? '/api/v1/admin/uploads' : '/api/v1/uploads';
    final start = await call('POST', base, body: {
      'kind': kind,
      'fileName': file.uri.pathSegments.last,
      'contentType': contentType,
      'sizeBytes': size,
    });
    final id = start['id'] as String;
    final partSize = start['partSize'] as int;
    final parts = (start['parts'] as List).cast<AcademyData>();
    // R2 is a different host: use the system trust store (user CAs are still
    // rejected by Android's default network security config).
    final r2 = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final done = <AcademyData>[];
    var sent = 0;
    try {
      for (final part in parts) {
        if (cancelled?.call() == true) throw const AcademyException('Upload cancelled.');
        final number = part['partNumber'] as int;
        final offset = (number - 1) * partSize;
        final length = (offset + partSize > size) ? size - offset : partSize;
        String? etag;
        for (var attempt = 1; etag == null; attempt++) {
          try {
            final req = await r2.putUrl(Uri.parse(part['url'] as String));
            req.contentLength = length;
            var partSent = 0;
            await req.addStream(file.openRead(offset, offset + length).map((chunk) {
              partSent += chunk.length;
              onProgress?.call((sent + partSent) / size);
              return chunk;
            }));
            final res = await req.close().timeout(const Duration(minutes: 5));
            await res.drain<void>();
            if (res.statusCode != 200) throw HttpException('part ${res.statusCode}');
            etag = res.headers.value('etag');
          } catch (_) {
            if (attempt >= 3) {
              throw const AcademyException(
                  'Upload failed. Check your connection and try again.');
            }
            await Future<void>.delayed(Duration(seconds: attempt * 2));
          }
        }
        sent += length;
        done.add({'partNumber': number, 'etag': etag});
      }
      await call('POST', '$base/$id/complete', body: {'parts': done});
      onProgress?.call(1);
      return id;
    } catch (_) {
      unawaited(call('DELETE', '$base/$id').catchError((_) => <String, dynamic>{}));
      rethrow;
    } finally {
      r2.close(force: true);
    }
  }
}

class _Unauthorized implements Exception {
  const _Unauthorized();
}
