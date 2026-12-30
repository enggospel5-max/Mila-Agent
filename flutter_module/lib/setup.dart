import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'mila_runtime.dart';

class MilaPermissionSetupApp extends StatelessWidget {
  const MilaPermissionSetupApp({super.key});

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final light = lightDynamic ??
            ColorScheme.fromSeed(
              seedColor: const Color(0xFF527A92),
              brightness: Brightness.light,
              dynamicSchemeVariant: DynamicSchemeVariant.expressive,
            );
        final dark = darkDynamic ??
            ColorScheme.fromSeed(
              seedColor: const Color(0xFF527A92),
              brightness: Brightness.dark,
              dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
            );
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Mila Agent',
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: light,
            scaffoldBackgroundColor: light.surface,
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorScheme: dark,
            scaffoldBackgroundColor: dark.surface,
          ),
          home: const _MilaPermissionSetupPage(),
        );
      },
    );
  }
}

class _MilaPermissionSetupPage extends StatefulWidget {
  const _MilaPermissionSetupPage();

  @override
  State<_MilaPermissionSetupPage> createState() => _MilaPermissionSetupPageState();
}

class _MilaPermissionSetupPageState extends State<_MilaPermissionSetupPage>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _busy = false;
  bool _accessibility = false;
  bool _overlay = false;
  bool _notifications = false;
  bool _battery = false;
  String _message = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final dashboard = await MilaNative.dashboard();
      if (!mounted) return;
      setState(() {
        _accessibility = dashboard['accessibilityEnabled'] == true;
        _overlay = dashboard['overlayPermissionGranted'] == true;
        _notifications = dashboard['notificationPermissionGranted'] == true;
        _battery = dashboard['batteryOptimizationIgnored'] == true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runPermission(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refresh();
    }
  }

  Future<void> _enableAccessibility() => _runPermission(
        () => MilaNative.openSystemSettings('accessibility'),
      );

  Future<void> _enableOverlay() => _runPermission(
        () => MilaNative.openSystemSettings('overlay'),
      );

  Future<void> _enableNotifications() => _runPermission(() async {
        await Permission.notification.request();
      });

  Future<void> _enableBattery() => _runPermission(() async {
        final result = await Permission.ignoreBatteryOptimizations.request();
        if (!result.isGranted && mounted) {
          await MilaNative.openSystemSettings('battery');
        }
      });

  Future<void> _openWorkspace() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      final dashboard = await MilaNative.dashboard();
      if (dashboard['accessibilityEnabled'] != true) {
        await MilaNative.openSystemSettings('accessibility');
        if (mounted) {
          setState(() => _message = 'Enable Mila Accessibility, then return here.');
        }
        return;
      }
      if (dashboard['overlayPermissionGranted'] != true) {
        await MilaNative.openSystemSettings('overlay');
        if (mounted) {
          setState(() => _message = 'Allow display over other apps, then return here.');
        }
        return;
      }
      final result = await MilaNative.floating();
      if (result['started'] == true) {
        await SystemNavigator.pop();
      } else if (mounted) {
        setState(() => _message = (result['message'] ?? 'Mila could not open the workspace.').toString());
      }
    } catch (error) {
      if (mounted) setState(() => _message = 'Could not open Mila: ' + error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 22, 18, 28),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate(
                        [
                          Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Icon(
                                  Icons.ads_click_rounded,
                                  color: scheme.onPrimaryContainer,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Mila Agent',
                                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.6,
                                          ),
                                    ),
                                    Text(
                                      'Floating automation workspace',
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 26),
                          _PermissionRow(
                            icon: Icons.accessibility_new_rounded,
                            title: 'Accessibility',
                            requiredPermission: true,
                            enabled: _accessibility,
                            onPressed: _enableAccessibility,
                          ),
                          _PermissionRow(
                            icon: Icons.layers_rounded,
                            title: 'Display over other apps',
                            requiredPermission: true,
                            enabled: _overlay,
                            onPressed: _enableOverlay,
                          ),
                          _PermissionRow(
                            icon: Icons.notifications_active_outlined,
                            title: 'Notifications',
                            requiredPermission: false,
                            enabled: _notifications,
                            onPressed: _enableNotifications,
                          ),
                          _PermissionRow(
                            icon: Icons.battery_saver_outlined,
                            title: 'Unrestricted battery',
                            requiredPermission: false,
                            enabled: _battery,
                            onPressed: _enableBattery,
                          ),
                          if (_message.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              _message,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.error,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 22),
                          FilledButton.icon(
                            onPressed: _busy ? null : _openWorkspace,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.open_in_new_rounded),
                            label: const Text('Open floating workspace'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: TextButton(
                              onPressed: _busy ? null : _refresh,
                              child: const Text('Refresh permissions'),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Center(
                            child: Text(
                              'Screen capture is requested only by automations that need it.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.requiredPermission,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final bool requiredPermission;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      color: scheme.surfaceContainerLow,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
        leading: CircleAvatar(
          backgroundColor: enabled ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          child: Icon(
            icon,
            color: enabled ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(requiredPermission ? 'Required' : 'Recommended'),
        trailing: Icon(
          enabled ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
          color: enabled ? scheme.primary : scheme.onSurfaceVariant,
        ),
        onTap: enabled ? null : onPressed,
      ),
    );
  }
}
