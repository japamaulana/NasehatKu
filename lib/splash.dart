import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'reader.dart';
import 'store.dart';
import 'theme.dart';

/// Layar logo saat aplikasi dibuka, lalu beranda setelah data siap
/// dan logo tampil paling sedikit selama [minimum].
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.store, required this.minimum});

  final Store store;
  final Duration minimum;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  late final Timer _timer;
  bool _shownLongEnough = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_check);
    _timer = Timer(widget.minimum, () {
      _shownLongEnough = true;
      _check();
    });
  }

  void _check() {
    if (_ready || !_shownLongEnough || widget.store.loading) return;
    setState(() => _ready = true);
    widget.store.removeListener(_check);
  }

  @override
  void dispose() {
    _timer.cancel();
    widget.store.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 450),
    child: _ready
        ? HomePage(key: const ValueKey('home'), store: widget.store)
        : const SplashScreen(key: ValueKey('splash')),
  );
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ground,
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.scale(scale: 0.9 + 0.1 * t, child: child),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/logo.png',
                      width: 168,
                      height: 168,
                      semanticLabel: 'Logo Dewa, Official Desa Wadas',
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'NasehatKu',
                      style: TextStyle(
                        color: brownDark,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 48),
            child: SizedBox(
              width: 96,
              child: LinearProgressIndicator(
                color: brown,
                backgroundColor: line,
                minHeight: 3,
                borderRadius: BorderRadius.all(Radius.circular(2)),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
