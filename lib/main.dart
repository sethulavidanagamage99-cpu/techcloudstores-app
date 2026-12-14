import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_v2ray_client/flutter_v2ray.dart';

const String supabaseUrl = 'https://tltbeehmepndzdfciudo.supabase.co';
const String supabaseAnonKey = 'sb_publishable_fjPqhkXFUyeusaZekHtuXw_eA_Gmd_W';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const TechCloudApp());
}

final sb = Supabase.instance.client;

class TechCloudApp extends StatelessWidget {
  const TechCloudApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TechCloud VPN',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF07090E),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8B5CF6),
          secondary: Color(0xFF06B6D4),
        ),
      ),
      home: StreamBuilder<AuthState>(
        stream: sb.auth.onAuthStateChange,
        builder: (context, snapshot) {
          final session = sb.auth.currentSession;
          return session == null ? const LoginScreen() : const DashboardScreen();
        },
      ),
    );
  }
}

// ==================== 1. LOGIN SCREEN ====================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _signIn() async {
    setState(() => _loading = true);
    try {
      await sb.auth.signInWithPassword(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.bolt_rounded, size: 64, color: Color(0xFF06B6D4)),
              const SizedBox(height: 12),
              const Text(
                'TECHCLOUD VPN',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 1.2),
              ),
              const Text(
                'Sign in with your TechCloud Stores account',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email Address',
                  filled: true,
                  fillColor: const Color(0xFF0F131E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _passCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Password',
                  filled: true,
                  fillColor: const Color(0xFF0F131E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: _loading ? null : _signIn,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  _loading ? 'Signing In...' : 'Sign In & Load Packages',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== 2. PACKAGES & VPN CONNECT DASHBOARD ====================
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final V2ray _v2ray;
  List> _packages = [];
  Map<String, dynamic>? _selectedPkg;
  bool _loadingPackages = true;
  bool _isConnected = false;
  String _speedText = '0 KB/s ↓ • 0 KB/s ↑';

  @override
  void initState() {
    super.initState();
    _v2ray = V2ray(
      onStatusChanged: (status) {
        if (!mounted) return;
        setState(() {
          _isConnected = status.state.toUpperCase() == 'CONNECTED';
          _speedText = '${status.downloadSpeed} ↓ • ${status.uploadSpeed} ↑';
        });
      },
    );
    _initV2rayAndPackages();
  }

  Future<void> _initV2rayAndPackages() async {
    await _v2ray.initialize(
      notificationIconResourceType: 'mipmap',
      notificationIconResourceName: 'ic_launcher',
    );
    await _fetchApprovedPackages();
  }

  Future<void> _fetchApprovedPackages() async {
    setState(() => _loadingPackages = true);
    final email = sb.auth.currentUser?.email;
    if (email == null) return;

    final res = await sb
        .from('orders')
        .select()
        .ilike('user_email', email)
        .eq('status', 'approved')
        .order('created_at', ascending: false);

    final list = List>.from(res)
        .where((o) => (o['v2ray_link'] ?? '').toString().isNotEmpty)
        .toList();

    setState(() {
      _packages = list;
      if (_packages.isNotEmpty && _selectedPkg == null) {
        _selectedPkg = _packages.first;
      }
      _loadingPackages = false;
    });
  }

  Future<void> _toggleConnection() async {
    if (_isConnected) {
      await _v2ray.stopV2Ray();
      return;
    }

    if (_selectedPkg == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select an active package first!')),
      );
      return;
    }

    final rawLink = _selectedPkg!['v2ray_link'].toString().trim();
    final V2RayURL parser = V2ray.parseFromURL(rawLink);

    final bool granted = await _v2ray.requestPermission();
    if (!granted) return;

    await _v2ray.startV2Ray(
      remark: _selectedPkg!['plan_name'] ?? 'TechCloud SG1',
      config: parser.getFullConfiguration(),
      proxyOnly: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = sb.auth.currentUser?.email ?? '';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F19),
        title: const Text('TechCloud VPN', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchApprovedPackages,
            tooltip: 'Refresh Packages',
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            onPressed: () => sb.auth.signOut(),
            tooltip: 'Sign Out',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFF0F131E),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: _isConnected ? const Color(0xFF10B981) : Colors.white12,
                  width: 1.5,
                ),
              ),
              child: Column(
                children: [
                  Text(userEmail, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  const SizedBox(height: 14),
                  GestureDetector(
                    onTap: _toggleConnection,
                    child: Container(
                      width: 118,
                      height: 118,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: _isConnected
                              ? [const Color(0xFF10B981), const Color(0xFF059669)]
                              : [const Color(0xFF7C3AED), const Color(0xFF0891B2)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (_isConnected ? const Color(0xFF10B981) : const Color(0xFF7C3AED))
                                .withValues(alpha: 0.4),
                            blurRadius: 24,
                          ),
                        ],
                      ),
                      child: Icon(
                        _isConnected ? Icons.power_settings_new_rounded : Icons.bolt_rounded,
                        size: 52,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _isConnected ? 'CONNECTED' : 'TAP TO ACTIVATE',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: _isConnected ? const Color(0xFF34D399) : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedPkg != null
                        ? '${_selectedPkg!['plan_name']} (${_selectedPkg!['isp']})'
                        : 'No active plan selected',
                    style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Text(_speedText, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),

            const SizedBox(height: 22),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'MY ACTIVE PACKAGES',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white60),
              ),
            ),
            const SizedBox(height: 10),

            Expanded(
              child: _loadingPackages
                  ? const Center(child: CircularProgressIndicator())
                  : _packages.isEmpty
                      ? const Center(
                          child: Text(
                            'No approved packages found.\nBuy a plan on techcloudstores.online first!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _packages.length,
                          itemBuilder: (context, index) {
                            final pkg = _packages[index];
                            final selected = _selectedPkg?['id'] == pkg['id'];
                            return Card(
                              color: selected ? const Color(0xFF1E1B4B) : const Color(0xFF0F131E),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: selected ? const Color(0xFF8B5CF6) : Colors.white10,
                                ),
                              ),
                              child: ListTile(
                                onTap: () async {
                                  if (_isConnected) await _v2ray.stopV2Ray();
                                  setState(() => _selectedPkg = pkg);
                                },
                                leading: const Icon(Icons.shield_rounded, color: Color(0xFF06B6D4)),
                                title: Text(
                                  pkg['plan_name'] ?? 'V2Ray Plan',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text('${pkg['isp']} • ${pkg['order_code']}'),
                                trailing: selected
                                    ? const Icon(Icons.check_circle, color: Color(0xFF34D399))
                                    : const Text('Select', style: TextStyle(color: Colors.white54)),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
