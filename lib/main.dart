import 'dart:io';

import 'package:flutter/material.dart';

import 'data/wal_repository.dart';
import 'state/depot_controller.dart';
import 'ui/screens/admin_screen.dart';
import 'ui/screens/customers_screen.dart';
import 'ui/screens/manifests_screen.dart';
import 'ui/screens/warehouse_screen.dart';
import 'ui/theme/app_theme.dart';
import 'ui/widgets/shared_widgets.dart';

void main() {
  runApp(const TirtaGasApp());
}

class TirtaGasApp extends StatefulWidget {
  const TirtaGasApp({
    super.key,
    this.controller,
    this.storageDirPath,
  });

  final DepotController? controller;
  final String? storageDirPath;

  @override
  State<TirtaGasApp> createState() => _TirtaGasAppState();
}

class _TirtaGasAppState extends State<TirtaGasApp> {
  late final DepotController _controller;
  late final bool _ownsController;
  late final Future<void> _initFuture;
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    final dirPath = widget.storageDirPath ??
        '${Directory.systemTemp.path}${Platform.pathSeparator}tirtagas_local_wal';
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        DepotController(
          repository: NdjsonWalRepository(directoryPath: dirPath),
        );
    _themeMode = _controller.themeMode;
    _controller.addListener(_onControllerChanged);
    _initFuture = _controller.initializeWithDemoIfEmpty();
  }

  void _onControllerChanged() {
    if (_controller.themeMode != _themeMode && mounted) {
      setState(() => _themeMode = _controller.themeMode);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TirtaGas — Depot Galon & Pangkalan LPG',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      home: FutureBuilder<void>(
        future: _initFuture,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        semanticsLabel: 'Memuat data ledger lokal',
                      ),
                      SizedBox(height: 12),
                      Text('Memuat data ledger lokal...'),
                    ],
                  ),
                ),
              ),
            );
          }
          if (snap.hasError) {
            return Scaffold(
              body: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Gagal memuat ledger WAL lokal: ${snap.error}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            );
          }
          return _DepotHomeShell(controller: _controller);
        },
      ),
    );
  }
}

class _DepotHomeShell extends StatefulWidget {
  const _DepotHomeShell({required this.controller});

  final DepotController controller;

  @override
  State<_DepotHomeShell> createState() => _DepotHomeShellState();
}

class _DepotHomeShellState extends State<_DepotHomeShell> {
  int _selectedIndex = 0;

  static const _titles = [
    'TirtaGas • Manifest Kurir',
    'TirtaGas • Gudang Wadah',
    'TirtaGas • Pelanggan & Titipan',
    'TirtaGas • Admin & Audit WAL',
  ];

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 600 && size.height >= 480;

    final pages = [
      ManifestsScreen(controller: ctrl),
      WarehouseScreen(controller: ctrl),
      CustomersScreen(controller: ctrl),
      AdminScreen(controller: ctrl),
    ];

    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.local_shipping_outlined),
        selectedIcon: Icon(Icons.local_shipping),
        label: 'Antar',
      ),
      NavigationDestination(
        icon: Icon(Icons.inventory_2_outlined),
        selectedIcon: Icon(Icons.inventory_2),
        label: 'Gudang',
      ),
      NavigationDestination(
        icon: Icon(Icons.people_outline),
        selectedIcon: Icon(Icons.people),
        label: 'Pelanggan',
      ),
      NavigationDestination(
        icon: Icon(Icons.admin_panel_settings_outlined),
        selectedIcon: Icon(Icons.admin_panel_settings),
        label: 'Admin',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titles[_selectedIndex],
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final tokens = AppTheme.tokensOf(context);
              final unlocked = ctrl.isAdminUnlocked;
              final label = unlocked ? 'Mode Admin aktif, ketuk untuk mengunci' : 'Mode Kurir, ketuk untuk buka kunci PIN Admin';
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Semantics(
                  button: true,
                  label: label,
                  excludeSemantics: true,
                  child: Tooltip(
                    message: label,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        if (unlocked) {
                          ctrl.lockAdmin();
                        } else {
                          showPinUnlockDialog(context, ctrl);
                        }
                      },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        child: Center(
                          child: StatusBadge(
                            label: unlocked ? 'Admin Aktif' : 'Kurir',
                            background: unlocked
                                ? tokens.successBg
                                : tokens.surfaceContainer,
                            foreground: unlocked
                                ? tokens.success
                                : tokens.mutedForeground,
                            borderColor: tokens.controlBorder,
                            icon: unlocked
                                ? Icons.lock_open
                                : Icons.badge_outlined,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: IntrinsicHeight(
                          child: NavigationRail(
                            selectedIndex: _selectedIndex,
                            onDestinationSelected: (idx) =>
                                setState(() => _selectedIndex = idx),
                            labelType: NavigationRailLabelType.all,
                            destinations: const [
                              NavigationRailDestination(
                                icon: Icon(Icons.local_shipping_outlined),
                                selectedIcon: Icon(Icons.local_shipping),
                                label: Text('Antar'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.inventory_2_outlined),
                                selectedIcon: Icon(Icons.inventory_2),
                                label: Text('Gudang'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.people_outline),
                                selectedIcon: Icon(Icons.people),
                                label: Text('Pelanggan'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.admin_panel_settings_outlined),
                                selectedIcon: Icon(Icons.admin_panel_settings),
                                label: Text('Admin'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: pages[_selectedIndex]),
                ],
              )
            : pages[_selectedIndex],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
              destinations: destinations,
            ),
    );
  }
}
