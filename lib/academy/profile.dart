part of '../main.dart';

// Google sign-in, onboarding / profile editing, install ping and analytics.

// ---------------------------------------------------------------------------
// Analytics. Firebase Analytics is only active when the build contains
// android/app/google-services.json (the Gradle plugin is applied only then).
// Without it, Firebase.initializeApp fails and every call here is a no-op.
// Our own stats (installs, active students, views, revenue) come from the API.
// ---------------------------------------------------------------------------
class Analytics {
  static FirebaseAnalytics? _fa;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
      _fa = FirebaseAnalytics.instance;
    } catch (_) {
      _fa = null; // no google-services.json in this build
    }
    unawaited(_ping());
  }

  static void event(String name, [Map<String, Object>? params]) {
    final fa = _fa;
    if (fa == null) return;
    unawaited(fa.logEvent(name: name, parameters: params).catchError((_) {}));
  }

  static void login(String method) {
    final fa = _fa;
    if (fa == null) return;
    unawaited(fa.logLogin(loginMethod: method).catchError((_) {}));
  }

  /// Counts installs and app opens on the dashboard. The id is random, stored
  /// in the Keystore-backed storage, and says nothing about the person.
  static Future<void> _ping() async {
    const storage = FlutterSecureStorage();
    try {
      var id = await storage.read(key: 'install_id');
      if (id == null || id.length < 16) {
        final r = Random.secure();
        id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await storage.write(key: 'install_id', value: id);
      }
      await Api.instance.publicPost('/api/v1/app/ping', {
        'installId': id,
        'versionCode': await installedVersionCode(),
        'platform': 'android',
      });
    } catch (_) {/* offline or old server: ignore */}
  }
}

// ---------------------------------------------------------------------------
// Google sign-in. The Web OAuth client id comes from the server
// (GET /auth/config), so no app rebuild is needed to switch it on. The Android
// OAuth client (package + SHA-1) must exist in the same Google Cloud project.
// ---------------------------------------------------------------------------
class GoogleAuth {
  static AcademyData? _config;
  static bool _initialized = false;

  /// Returns the Web client id when Google sign-in is enabled on the server.
  static Future<String?> clientId() async {
    try {
      _config ??= await Api.instance.publicGet('/api/v1/auth/config');
      final id = '${_config!['googleClientId'] ?? ''}';
      return _config!['google'] == true && id.isNotEmpty ? id : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> signIn() async {
    final serverClientId = await clientId();
    if (serverClientId == null) {
      throw const AcademyException('Google sign-in is not available yet.');
    }
    final gs = GoogleSignIn.instance;
    if (!_initialized) {
      await gs.initialize(serverClientId: serverClientId);
      _initialized = true;
    }
    GoogleSignInAccount account;
    try {
      account = await gs.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AcademyException('Google sign-in was cancelled.', 'cancelled');
      }
      throw AcademyException(
          'Google sign-in failed. Check that Google Play services are up to date.', e.code.name);
    }
    final token = account.authentication.idToken;
    if (token == null) {
      throw const AcademyException('Google did not return a sign-in token. Try again.');
    }
    // Sign out of the Google picker so the next sign-in can choose an account.
    unawaited(gs.signOut().catchError((_) {}));
    await Api.instance.loginWithGoogle(token);
    Analytics.login('google');
  }
}

class GoogleSignInButton extends StatefulWidget {
  final bool busy;
  final ValueChanged<bool> onBusy;
  const GoogleSignInButton({super.key, required this.busy, required this.onBusy});
  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  late final Future<String?> _enabled = GoogleAuth.clientId();

  Future<void> _go() async {
    widget.onBusy(true);
    try {
      await GoogleAuth.signIn();
    } on AcademyException catch (e) {
      if (mounted && e.diagnostic != 'cancelled') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Google sign-in failed. Try again.')));
      }
    } finally {
      widget.onBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _enabled,
        builder: (context, snap) {
          if (snap.data == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              OutlinedButton.icon(
                onPressed: widget.busy ? null : _go,
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Text('G',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF4285F4))),
                label: const Text('Continue with Google',
                    style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
              ),
              const SizedBox(height: 14),
              const Row(children: [
                Expanded(child: Divider()),
                Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text('or use email', style: TextStyle(color: blueGrey, fontSize: 12))),
                Expanded(child: Divider()),
              ]),
            ]),
          );
        },
      );
}

// ---------------------------------------------------------------------------
// Onboarding (first sign-in) and profile editing share one form.
// ---------------------------------------------------------------------------
const experienceLevels = {
  'beginner': 'Beginner – new to AC repair',
  'some': 'Some experience',
  'professional': 'Working technician',
};

const indianStates = [
  'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chhattisgarh', 'Goa', 'Gujarat',
  'Haryana', 'Himachal Pradesh', 'Jharkhand', 'Karnataka', 'Kerala', 'Madhya Pradesh',
  'Maharashtra', 'Manipur', 'Meghalaya', 'Mizoram', 'Nagaland', 'Odisha', 'Punjab', 'Rajasthan',
  'Sikkim', 'Tamil Nadu', 'Telangana', 'Tripura', 'Uttar Pradesh', 'Uttarakhand', 'West Bengal',
  'Andaman and Nicobar Islands', 'Chandigarh', 'Dadra and Nagar Haveli and Daman and Diu',
  'Delhi', 'Jammu and Kashmir', 'Ladakh', 'Lakshadweep', 'Puducherry', 'Other / outside India',
];

class ProfileForm extends StatefulWidget {
  /// true = first-run onboarding (cannot be skipped), false = edit profile.
  final bool onboarding;
  const ProfileForm({super.key, this.onboarding = false});
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final _user = Api.instance.session.value;
  late final _name = TextEditingController(text: _user?.name ?? '');
  late final _phone = TextEditingController(text: _localPhone(_user?.phone ?? ''));
  late final _city = TextEditingController(text: _user?.city ?? '');
  late String? _state = indianStates.contains(_user?.state) ? _user!.state : null;
  late String? _experience = experienceLevels.containsKey(_user?.experience) ? _user!.experience : null;
  bool _saving = false;

  static String _localPhone(String p) => p.startsWith('91') && p.length == 12 ? p.substring(2) : p;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    String? problem;
    if (_name.text.trim().isEmpty) {
      problem = 'Enter your name.';
    } else if (digits.length != 10 && (digits.length < 11 || digits.length > 15)) {
      problem = 'Enter your 10-digit mobile number.';
    } else if (_city.text.trim().isEmpty) {
      problem = 'Enter your city.';
    } else if (_state == null) {
      problem = 'Choose your state.';
    } else if (_experience == null) {
      problem = 'Choose your experience level.';
    }
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    setState(() => _saving = true);
    try {
      await Api.instance.updateMe({
        'name': _name.text.trim(),
        'phone': digits,
        'city': _city.text.trim(),
        'state': _state,
        'experience': _experience,
        'completeOnboarding': true,
      });
      if (widget.onboarding) {
        Analytics.event('onboarding_complete', {'experience': _experience!});
      } else if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
      }
    } catch (e) {
      if (mounted) showAcademyError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: widget.onboarding
            ? AppBar(
                title: const Text('Welcome!'),
                automaticallyImplyLeading: false,
                actions: [
                  TextButton(onPressed: () => Api.instance.logout(), child: const Text('Sign out')),
                ],
              )
            : AppBar(title: const Text('Edit profile')),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            if (widget.onboarding) ...[
              const Text('Tell us a little about you',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: navy)),
              const SizedBox(height: 6),
              const Text(
                  'The academy uses this to confirm your payments, help you on WhatsApp and suggest the right course.',
                  style: TextStyle(color: blueGrey)),
              const SizedBox(height: 22),
            ],
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(16)],
              decoration: const InputDecoration(
                  labelText: 'Mobile / WhatsApp number',
                  prefixIcon: Icon(Icons.phone_outlined),
                  prefixText: '+91 ',
                  helperText: '10-digit Indian number'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _city,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'City / town', prefixIcon: Icon(Icons.location_city_outlined)),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _state,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'State', prefixIcon: Icon(Icons.map_outlined)),
              items: [for (final s in indianStates) DropdownMenuItem(value: s, child: Text(s))],
              onChanged: (v) => setState(() => _state = v),
            ),
            const SizedBox(height: 18),
            const Text('Your experience with AC repair', style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 6),
            RadioGroup<String>(
              groupValue: _experience,
              onChanged: (v) => setState(() => _experience = v),
              child: Column(children: [
                for (final e in experienceLevels.entries)
                  RadioListTile<String>(value: e.key, title: Text(e.value), contentPadding: EdgeInsets.zero),
              ]),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: _saving
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(widget.onboarding ? 'Continue' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ]),
        ),
      );
}

/// Opens an external link (UPI app, WhatsApp, email). Returns false if no app handles it.
Future<bool> openExternal(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Uri whatsappUri(String number, String text) =>
    Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');
