import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Alamat web SIKAP Darussalam 2.
const String kAppUrl = 'https://sikap.darussalam2.com';

/// Channel ke kode Android asli untuk cek lokasi palsu.
const MethodChannel kSecurityChannel =
    MethodChannel('com.nandradigital.sikapdarsta/security');

const Color kBrandGreen = Color(0xFF12503E);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SikapDarstaApp());
}

class SikapDarstaApp extends StatelessWidget {
  const SikapDarstaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sikap Darsta',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: kBrandGreen),
        useMaterial3: true,
      ),
      home: const WebViewScreen(),
    );
  }
}

/// Bantuan izin lokasi.
class LocationHelper {
  /// Minta izin lokasi ke pengguna. Mengembalikan true jika diizinkan.
  static Future<bool> ensurePermission() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// Ambil posisi terbaru. Mengembalikan null jika gagal.
  static Future<Position?> currentPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(const Duration(seconds: 15));
    } catch (_) {
      return null;
    }
  }
}

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  WebViewController? _controller;
  StreamSubscription<Position>? _positionSub;
  Timer? _mockTimer;

  bool _loading = true;
  bool _mocked = false;
  bool _checkingMock = false;
  bool _locationDenied = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initWebView();
    _initLocationGuard();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _mockTimer?.cancel();
    super.dispose();
  }

  Future<void> _initWebView() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(kBrandGreen)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _loading = true;
              _error = null;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _loading = false);
          },
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _loading = progress < 100);
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            final isMainFrame = error.isForMainFrame ?? true;
            if (isMainFrame) {
              setState(() {
                _error = error.description;
                _loading = false;
              });
            }
          },
          onNavigationRequest: (_) => NavigationDecision.navigate,
        ),
      );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      await platform.setGeolocationEnabled(true);
      await platform.setGeolocationPermissionsPromptCallbacks(
        onShowPrompt: (GeolocationPermissionsRequestParams request) async {
          final granted = await LocationHelper.ensurePermission();
          if (mounted) {
            setState(() => _locationDenied = !granted);
          }
          return GeolocationPermissionsResponse(
            allow: granted,
            retain: true,
          );
        },
      );
    }

    await controller.loadRequest(Uri.parse(kAppUrl));
    if (!mounted) return;
    setState(() => _controller = controller);
  }

  Future<void> _initLocationGuard() async {
    final granted = await LocationHelper.ensurePermission();
    if (mounted) {
      setState(() => _locationDenied = !granted);
    }

    // Cek posisi terakhir yang tersimpan.
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        _updateMock(last.isMocked);
      }
    } catch (_) {
      // Abaikan.
    }

    // Pantau posisi langsung. Setiap posisi palsu langsung mengunci layar.
    try {
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).listen(
        (position) => _updateMock(position.isMocked),
        onError: (_) {},
      );
    } catch (_) {
      // Abaikan.
    }

    // Cek tambahan di sisi Android setiap 3 detik.
    _mockTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkNativeMock();
    });
    _checkNativeMock();
  }

  Future<void> _checkNativeMock() async {
    try {
      final result =
          await kSecurityChannel.invokeMethod<bool>('isMockLocation') ?? false;
      if (result) {
        _updateMock(true);
      }
    } catch (_) {
      // Abaikan.
    }
  }

  Future<void> _recheckMock() async {
    if (_checkingMock) return;
    setState(() => _checkingMock = true);

    bool mocked = false;
    final position = await LocationHelper.currentPosition();
    if (position != null) {
      mocked = position.isMocked;
    } else {
      try {
        mocked =
            await kSecurityChannel.invokeMethod<bool>('isMockLocation') ??
                false;
      } catch (_) {
        mocked = true;
      }
    }

    if (!mounted) return;
    setState(() {
      _checkingMock = false;
      _mocked = mocked;
    });
  }

  Future<void> _retryLocationPermission() async {
    final granted = await LocationHelper.ensurePermission();
    if (!mounted) return;
    setState(() => _locationDenied = !granted);
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Izin lokasi ditolak. Aktifkan izin lokasi untuk Sikap Darsta di Pengaturan Android.',
          ),
        ),
      );
    }
  }

  void _updateMock(bool value) {
    if (!mounted) return;
    if (value != _mocked) {
      setState(() => _mocked = value);
    }
  }

  Future<void> _reload() async {
    setState(() {
      _error = null;
      _loading = true;
    });
    await _controller?.loadRequest(Uri.parse(kAppUrl));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final controller = _controller;
        if (!_mocked && controller != null && await controller.canGoBack()) {
          await controller.goBack();
          return;
        }
        await SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: kBrandGreen,
        body: SafeArea(
          child: Stack(
            children: [
              if (_controller != null)
                WebViewWidget(controller: _controller!),

              // Bar progres saat halaman dimuat.
              if (_loading)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(minHeight: 3),
                ),

              // Peringatan izin lokasi.
              if (_locationDenied && !_mocked)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Material(
                    color: const Color(0xFFFFF3CD),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.location_off,
                            color: Color(0xFF8A6D3B),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Izin lokasi belum aktif. Absen membutuhkan lokasi GPS.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF8A6D3B),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _retryLocationPermission,
                            child: const Text('Izinkan'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Halaman gagal dimuat.
              if (_error != null)
                _ErrorView(description: _error!, onRetry: _reload),

              // Kunci layar saat lokasi palsu terdeteksi.
              if (_mocked) _MockLocationBlocker(
                checking: _checkingMock,
                onRecheck: _recheckMock,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.description, required this.onRetry});

  final String description;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.white,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off_rounded, size: 56, color: Colors.grey),
                const SizedBox(height: 12),
                const Text(
                  'Tidak dapat memuat halaman',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MockLocationBlocker extends StatelessWidget {
  const _MockLocationBlocker({
    required this.checking,
    required this.onRecheck,
  });

  final bool checking;
  final VoidCallback onRecheck;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xFF7F1D1D),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 72,
                  color: Colors.white,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Lokasi Palsu Terdeteksi',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Aplikasi Fake GPS atau lokasi palsu sedang aktif. '
                  'Matikan aplikasi tersebut dan matikan opsi lokasi palsu '
                  'di Pengaturan Pengembang, lalu periksa lagi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.white70),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: checking ? null : onRecheck,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF7F1D1D),
                  ),
                  child: checking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Periksa Lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
