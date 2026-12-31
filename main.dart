import 'dart:async';

import 'package:abm_madrasa/core/network/connectivity_provider.dart';
import 'package:abm_madrasa/core/router/app_router.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/core/utils/size_config.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Safety net: in release, a widget that throws while building would otherwise
  // paint as a blank/transparent box (how the teacher attendance list once
  // looked). Replace that with a small, visible "couldn't display this" card so
  // a failure is never a silent blank. Debug keeps Flutter's full red error view.
  if (kReleaseMode) {
    ErrorWidget.builder = (FlutterErrorDetails details) => const _AppErrorView();
  }
  runApp(
    const ProviderScope(
      child: ABMMadrasaApp(),
    ),
  );
}

/// Visible fallback shown (release only) in place of a widget that threw while
/// building, instead of the default blank box. Self-contained: it supplies its
/// own Directionality and explicit text styles, so it renders even if the
/// failure happens above `MaterialApp` (no Theme/Directionality in scope).
class _AppErrorView extends StatelessWidget {
  const _AppErrorView();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        margin: const EdgeInsets.all(AbmTokens.s16),
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: AbmTokens.danger.withValues(alpha: 0.08),
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.danger.withValues(alpha: 0.35)),
        ),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.alertTriangle,
                    color: AbmTokens.danger, size: 18),
                SizedBox(width: AbmTokens.s8),
                Text(
                  'Couldn’t display this',
                  style: TextStyle(
                      color: AbmTokens.danger,
                      fontWeight: FontWeight.w700,
                      fontSize: 14),
                ),
              ],
            ),
            SizedBox(height: AbmTokens.s8),
            Text(
              'Something went wrong while showing this section. Please go back and try again.',
              style: TextStyle(color: AbmTokens.ink, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

class ABMMadrasaApp extends ConsumerWidget {
  const ABMMadrasaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    
    return MaterialApp.router(
      title: 'Anas Bin Malik Centre',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      darkTheme: darkAppTheme,
      themeMode: ThemeMode.light,
      routerConfig: router,
      scrollBehavior: const AppScrollBehavior(),
      builder: (context, child) {
        // Initialize SizeConfig
        SizeConfig().init(context);
        // A global offline banner sits above every screen (incl. login), so the
        // user is told the moment the internet drops.
        return _ConnectivityBanner(child: child ?? const SizedBox.shrink());
      },
    );
  }
}

/// Shows a persistent red "No internet connection" bar above the app whenever
/// the device is offline, and a brief green "Back online" bar when it returns.
class _ConnectivityBanner extends ConsumerStatefulWidget {
  const _ConnectivityBanner({required this.child});
  final Widget child;

  @override
  ConsumerState<_ConnectivityBanner> createState() => _ConnectivityBannerState();
}

class _ConnectivityBannerState extends ConsumerState<_ConnectivityBanner> {
  bool _showBackOnline = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watch transitions so we can flash a short "Back online" confirmation the
    // moment the connection is restored.
    ref.listen<AsyncValue<bool>>(connectivityProvider, (prev, next) {
      final wasOnline = prev?.value ?? true;
      final isOnline = next.value ?? true;
      if (!wasOnline && isOnline) {
        _timer?.cancel();
        setState(() => _showBackOnline = true);
        _timer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _showBackOnline = false);
        });
      } else if (!isOnline && _showBackOnline) {
        _timer?.cancel();
        setState(() => _showBackOnline = false);
      }
    });

    // Default to online while the first connectivity check resolves, so nothing
    // flashes on a normal launch.
    final online = ref.watch(connectivityProvider).maybeWhen(
          data: (v) => v,
          orElse: () => true,
        );

    Widget? bar;
    if (!online) {
      bar = _StatusBar(
        color: AbmTokens.danger,
        icon: LucideIcons.wifiOff,
        label: 'No internet connection',
      );
    } else if (_showBackOnline) {
      bar = _StatusBar(
        color: AbmTokens.success,
        icon: LucideIcons.wifi,
        label: 'Back online',
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, anim) => SizeTransition(
              sizeFactor: anim,
              alignment: Alignment.topCenter,
              child: child,
            ),
            child: bar ?? const SizedBox(width: double.infinity),
          ),
          Expanded(child: widget.child),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.color, required this.icon, required this.label});

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      key: ValueKey(label),
      bottom: false,
      child: Container(
        width: double.infinity,
        color: color,
        padding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AbmTokens.onBrand, size: 16),
            const SizedBox(width: AbmTokens.s8),
            Text(
              label,
              style: AbmType.secondary.copyWith(
                  color: AbmTokens.onBrand, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
