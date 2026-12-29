import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/transportation/domain/transport_models.dart';
import 'package:abm_madrasa/features/transportation/presentation/transport_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/institute_banner_chip.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

// Per-category accent tokens — one restrained visual language.
const _vehicleAccent = AbmTokens.brand;
const _driverAccent = AbmTokens.success;
const _routeAccent = AbmTokens.gold;
const _studentAccent = AbmTokens.warning;

extension _AsyncValueExt<T> on AsyncValue<T> {
  T? get valueOrNull => asData?.value;
}

/// Token-styled input decoration for the fleet dialogs.
InputDecoration _fleetFieldDecoration({String? hint, String? label, IconData? icon}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: AbmType.secondary,
    labelText: label,
    labelStyle: AbmType.secondary,
    prefixIcon: icon != null ? Icon(icon, size: 18, color: AbmTokens.muted) : null,
    filled: true,
    fillColor: AbmTokens.fill,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.hairline)),
    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.hairline)),
    focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand, width: 2)),
  );
}

/// Field label used above dialog inputs.
Widget _fieldLabel(String text) =>
    Text(text, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600));

class FleetManagementScreen extends ConsumerStatefulWidget {
  const FleetManagementScreen({super.key});

  @override
  ConsumerState<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends ConsumerState<FleetManagementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging || _tabController.index != _currentTabIndex) {
        setState(() => _currentTabIndex = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(transportVehiclesProvider);
    final driversAsync = ref.watch(transportDriversProvider);
    final routesAsync = ref.watch(transportRoutesProvider);
    final assignmentsAsync = ref.watch(transportAssignmentsProvider);

    final vehicles = vehiclesAsync.valueOrNull ?? [];
    final drivers = driversAsync.valueOrNull ?? [];
    final routes = routesAsync.valueOrNull ?? [];
    final assignments = assignmentsAsync.valueOrNull ?? [];

    // Calculate fleet metrics
    final totalSeats = vehicles.fold<int>(0, (sum, v) => sum + v.capacity);
    final assignedDriversCount = vehicles.where((v) => v.driverId != null && v.driverId!.isNotEmpty).length;
    final totalStops = routes.fold<int>(0, (sum, r) => sum + r.pickupPoints.length);
    final assignedStudentsCount = assignments.length;
    final fleetUtilization = totalSeats > 0 ? ((assignedStudentsCount / totalSeats) * 100).clamp(0, 100).toInt() : 0;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            AbmTopBar(
              title: 'Fleet & Transport',
              subtitle: 'Manage vehicles, drivers, routes and student transit rosters',
              actions: [
                AbmIconButton(
                  icon: LucideIcons.refreshCw,
                  tooltip: 'Refresh Data',
                  onTap: () {
                    ref.invalidate(transportVehiclesProvider);
                    ref.invalidate(transportDriversProvider);
                    ref.invalidate(transportRoutesProvider);
                    ref.invalidate(transportAssignmentsProvider);
                    ref.invalidate(unassignedTransportStudentsProvider);
                  },
                ),
              ],
            ),

            // Institute switcher banner
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s8),
              child: const Align(
                alignment: Alignment.centerLeft,
                child: InstituteBannerChip(),
              ),
            ),
            const AbmHairline(),

            // Overview KPI Dashboard Cards
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 900;
                  final isMedium = constraints.maxWidth > 600;

                  final cards = [
                    _FleetKpiCard(
                      title: 'Fleet Vehicles',
                      value: '${vehicles.length}',
                      subtext: '$totalSeats total seats',
                      icon: LucideIcons.bus,
                      color: _vehicleAccent,
                      badge: '${vehicles.where((v) => v.isActive).length} Active',
                    ),
                    _FleetKpiCard(
                      title: 'Drivers',
                      value: '${drivers.length}',
                      subtext: '$assignedDriversCount on vehicle duty',
                      icon: LucideIcons.userCheck,
                      color: _driverAccent,
                      badge: '${drivers.length - assignedDriversCount} Standby',
                    ),
                    _FleetKpiCard(
                      title: 'Transit Routes',
                      value: '${routes.length}',
                      subtext: '$totalStops stops mapped',
                      icon: LucideIcons.mapPin,
                      color: _routeAccent,
                      badge: '${routes.where((r) => r.assignedVehicleId != null).length} Assigned',
                    ),
                    _FleetKpiCard(
                      title: 'Transport Students',
                      value: '$assignedStudentsCount',
                      subtext: '$fleetUtilization% capacity utilized',
                      icon: LucideIcons.users,
                      color: _studentAccent,
                      badge: '$totalSeats Seats Total',
                    ),
                  ];

                  if (isWide) {
                    return Row(
                      children: [
                        for (int i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(width: AbmTokens.s12),
                          Expanded(child: cards[i]),
                        ],
                      ],
                    );
                  } else if (isMedium) {
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: cards[0]),
                            const SizedBox(width: AbmTokens.s12),
                            Expanded(child: cards[1]),
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s12),
                        Row(
                          children: [
                            Expanded(child: cards[2]),
                            const SizedBox(width: AbmTokens.s12),
                            Expanded(child: cards[3]),
                          ],
                        ),
                      ],
                    );
                  } else {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final c in cards) ...[
                            SizedBox(width: 220, child: c),
                            const SizedBox(width: AbmTokens.s12),
                          ],
                        ],
                      ),
                    );
                  }
                },
              ),
            ),

            // Custom Segmented Navigation Bar
            Container(
              margin: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s4, AbmTokens.s16, AbmTokens.s4),
              decoration: BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: AbmTokens.br12,
                border: Border.all(color: AbmTokens.hairline),
              ),
              padding: const EdgeInsets.all(AbmTokens.s4),
              child: LayoutBuilder(
                builder: (context, constraints) => TabBar(
                  controller: _tabController,
                  isScrollable: constraints.maxWidth < 520,
                  tabAlignment: constraints.maxWidth < 520 ? TabAlignment.start : TabAlignment.fill,
                  labelColor: AbmTokens.onBrand,
                unselectedLabelColor: AbmTokens.muted,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: const BoxDecoration(
                  color: AbmTokens.brand,
                  borderRadius: AbmTokens.br8,
                ),
                labelStyle: AbmType.tiny.copyWith(fontWeight: FontWeight.w700),
                unselectedLabelStyle: AbmType.tiny.copyWith(fontWeight: FontWeight.w500),
                tabs: [
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.bus, size: 16),
                        const SizedBox(width: AbmTokens.s8),
                        const Text('Vehicles'),
                        const SizedBox(width: AbmTokens.s4),
                        _TabCounterBadge(count: vehicles.length, isSelected: _currentTabIndex == 0),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.userCheck, size: 16),
                        const SizedBox(width: AbmTokens.s8),
                        const Text('Drivers'),
                        const SizedBox(width: AbmTokens.s4),
                        _TabCounterBadge(count: drivers.length, isSelected: _currentTabIndex == 1),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.mapPin, size: 16),
                        const SizedBox(width: AbmTokens.s8),
                        const Text('Routes'),
                        const SizedBox(width: AbmTokens.s4),
                        _TabCounterBadge(count: routes.length, isSelected: _currentTabIndex == 2),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.users, size: 16),
                        const SizedBox(width: AbmTokens.s8),
                        const Text('Students'),
                        const SizedBox(width: AbmTokens.s4),
                        _TabCounterBadge(count: assignments.length, isSelected: _currentTabIndex == 3),
                      ],
                    ),
                  ),
                ],
                ),
              ),
            ),

            // Main Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _VehiclesListTab(onAdd: () => _showVehicleDialog()),
                  _DriversListTab(onAdd: () => _showDriverDialog()),
                  _RoutesListTab(onAdd: () => _showRouteDialog()),
                  _StudentAssignmentListTab(onAssign: () => _showAssignStudentDialog()),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddDialogForCurrentTab,
        backgroundColor: AbmTokens.brand,
        foregroundColor: AbmTokens.onBrand,
        icon: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
        label: Text(_getAddButtonLabel(), style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
      ),
    );
  }

  String _getAddButtonLabel() {
    return switch (_currentTabIndex) {
      0 => 'New Vehicle',
      1 => 'New Driver',
      2 => 'New Route',
      _ => 'Assign Student',
    };
  }

  void _showAddDialogForCurrentTab() {
    switch (_currentTabIndex) {
      case 0:
        _showVehicleDialog();
        break;
      case 1:
        _showDriverDialog();
        break;
      case 2:
        _showRouteDialog();
        break;
      default:
        _showAssignStudentDialog();
        break;
    }
  }

  // ── Vehicle Dialog ──────────────────────────────────────────────────────────
  void _showVehicleDialog([VehicleModel? existing]) {
    final plateCtrl = TextEditingController(text: existing?.plateNumber ?? '');
    final modelCtrl = TextEditingController(text: existing?.model ?? '');
    final capCtrl = TextEditingController(text: existing == null ? '14' : existing.capacity.toString());
    String? selectedDriverId = existing?.driverId;
    final drivers = ref.read(transportDriversProvider).valueOrNull ?? [];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(
                  color: _vehicleAccent.withValues(alpha: 0.12),
                  borderRadius: AbmTokens.br8,
                ),
                child: const Icon(LucideIcons.bus, color: _vehicleAccent, size: 20),
              ),
              const SizedBox(width: AbmTokens.s12),
              Text(existing == null ? 'Add Fleet Vehicle' : 'Edit Vehicle', style: AbmType.section),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('License Plate Number *'),
                  const SizedBox(height: AbmTokens.s8),
                  TextField(
                    controller: plateCtrl,
                    textCapitalization: TextCapitalization.characters,
                    style: AbmType.body,
                    decoration: _fleetFieldDecoration(hint: 'e.g. ABC 1234 or 5678-KSA', icon: LucideIcons.hash),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  _fieldLabel('Vehicle Model / Make *'),
                  const SizedBox(height: AbmTokens.s8),
                  TextField(
                    controller: modelCtrl,
                    style: AbmType.body,
                    decoration: _fleetFieldDecoration(hint: 'e.g. Toyota Coaster 2023 / Hyundai H1', icon: LucideIcons.gauge),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  _fieldLabel('Seating Capacity *'),
                  const SizedBox(height: AbmTokens.s8),
                  TextField(
                    controller: capCtrl,
                    keyboardType: TextInputType.number,
                    style: AbmType.body,
                    decoration: _fleetFieldDecoration(hint: 'e.g. 14, 25, 30', icon: LucideIcons.users),
                  ),
                  const SizedBox(height: AbmTokens.s8),
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: [14, 22, 30, 50].map((preset) {
                      return AbmChip(
                        label: '$preset seats',
                        onTap: () {
                          setDialogState(() => capCtrl.text = preset.toString());
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  _fieldLabel('Assign Default Driver (Optional)'),
                  const SizedBox(height: AbmTokens.s8),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedDriverId,
                    style: AbmType.body,
                    dropdownColor: AbmTokens.canvas,
                    decoration: _fleetFieldDecoration(icon: LucideIcons.userCheck),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('No Driver Assigned (Standby)')),
                      ...drivers.map((d) => DropdownMenuItem(value: d.id, child: Text('${d.fullName} (${d.phone})'))),
                    ],
                    onChanged: (v) => setDialogState(() => selectedDriverId = v),
                  ),
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
          actions: [
            AbmButton(
              label: 'Cancel',
              kind: AbmButtonKind.text,
              onPressed: () => Navigator.pop(ctx),
            ),
            AbmButton(
              label: existing == null ? 'Add Vehicle' : 'Save Changes',
              onPressed: () async {
                final plate = plateCtrl.text.trim();
                final model = modelCtrl.text.trim();
                final capacity = int.tryParse(capCtrl.text.trim()) ?? 14;

                if (plate.isEmpty || model.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Please enter license plate and model')),
                  );
                  return;
                }

                final vehicle = VehicleModel(
                  id: existing?.id ?? '',
                  plateNumber: plate,
                  model: model,
                  capacity: capacity,
                  instituteId: ref.read(selectedInstituteProvider).id,
                  isActive: true,
                  driverId: selectedDriverId,
                );

                final ctrl = ref.read(fleetManagementControllerProvider.notifier);
                try {
                  if (existing == null) {
                    await ctrl.addVehicle(vehicle);
                  } else {
                    await ctrl.updateVehicle(vehicle);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) {
                    String errMsg = friendlyErrorMessage(e);
                    if (e is DioException) {
                      final responseData = e.response?.data;
                      if (responseData is Map && responseData['message'] != null) {
                        errMsg = responseData['message'].toString();
                      }
                    }
                    if (errMsg.contains('duplicate key error') || errMsg.contains('E11000')) {
                      errMsg = 'A vehicle with this plate number already exists';
                    }
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(errMsg)));
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Driver Dialog ───────────────────────────────────────────────────────────
  void _showDriverDialog([DriverModel? existing]) {
    final nameCtrl = TextEditingController(text: existing?.fullName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final licenseCtrl = TextEditingController(text: existing?.licenseNumber ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AbmTokens.s8),
              decoration: BoxDecoration(
                color: _driverAccent.withValues(alpha: 0.12),
                borderRadius: AbmTokens.br8,
              ),
              child: const Icon(LucideIcons.userCheck, color: _driverAccent, size: 20),
            ),
            const SizedBox(width: AbmTokens.s12),
            Text(existing == null ? 'Register New Driver' : 'Edit Driver Profile', style: AbmType.section),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Driver Full Name *'),
              const SizedBox(height: AbmTokens.s8),
              TextField(
                controller: nameCtrl,
                textCapitalization: TextCapitalization.words,
                style: AbmType.body,
                decoration: _fleetFieldDecoration(hint: 'e.g. Tariq Al-Ghamdi', icon: LucideIcons.user),
              ),
              const SizedBox(height: AbmTokens.s12),
              _fieldLabel('Phone Number *'),
              const SizedBox(height: AbmTokens.s8),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                style: AbmType.body,
                decoration: _fleetFieldDecoration(hint: 'e.g. +966 50 123 4567', icon: LucideIcons.phone),
              ),
              const SizedBox(height: AbmTokens.s12),
              _fieldLabel('Driving License Number *'),
              const SizedBox(height: AbmTokens.s8),
              TextField(
                controller: licenseCtrl,
                style: AbmType.body,
                decoration: _fleetFieldDecoration(hint: 'e.g. DL-884920-KSA', icon: LucideIcons.shieldCheck),
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          AbmButton(
            label: existing == null ? 'Register Driver' : 'Save Changes',
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final phone = phoneCtrl.text.trim();
              final license = licenseCtrl.text.trim();

              if (name.isEmpty || phone.isEmpty || license.isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Please fill all driver details')),
                );
                return;
              }

              final driver = DriverModel(
                id: existing?.id ?? '',
                fullName: name,
                phone: phone,
                licenseNumber: license,
                instituteId: ref.read(selectedInstituteProvider).id,
                isActive: true,
              );

              final ctrl = ref.read(fleetManagementControllerProvider.notifier);
              try {
                if (existing == null) {
                  await ctrl.addDriver(driver);
                } else {
                  await ctrl.updateDriver(driver);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) {
                  String errMsg = friendlyErrorMessage(e);
                  if (e is DioException) {
                    final responseData = e.response?.data;
                    if (responseData is Map && responseData['message'] != null) {
                      errMsg = responseData['message'].toString();
                    }
                  }
                  if (errMsg.contains('duplicate key error') || errMsg.contains('E11000')) {
                    errMsg = 'A driver with this license number already exists';
                  }
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(errMsg)));
                }
              }
            },
          ),
        ],
      ),
    );
  }

  // ── Route Dialog ────────────────────────────────────────────────────────────
  void _showRouteDialog([RouteModel? existing]) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final newStopCtrl = TextEditingController();
    final stops = List<String>.from(existing?.pickupPoints ?? []);
    String? selectedVehicleId = existing?.assignedVehicleId;
    final vehicles = ref.read(transportVehiclesProvider).valueOrNull ?? [];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(
                  color: _routeAccent.withValues(alpha: 0.12),
                  borderRadius: AbmTokens.br8,
                ),
                child: const Icon(LucideIcons.mapPin, color: _routeAccent, size: 20),
              ),
              const SizedBox(width: AbmTokens.s12),
              Text(existing == null ? 'Create Transit Route' : 'Edit Transit Route', style: AbmType.section),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Route Name *'),
                  const SizedBox(height: AbmTokens.s8),
                  TextField(
                    controller: nameCtrl,
                    style: AbmType.body,
                    decoration: _fleetFieldDecoration(hint: 'e.g. Al-Malaz & Al-Sulaimaniyah Express', icon: LucideIcons.navigation),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  _fieldLabel('Assign Vehicle (Optional)'),
                  const SizedBox(height: AbmTokens.s8),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedVehicleId,
                    style: AbmType.body,
                    dropdownColor: AbmTokens.canvas,
                    decoration: _fleetFieldDecoration(icon: LucideIcons.bus),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('No Vehicle Assigned')),
                      ...vehicles.map((v) => DropdownMenuItem(
                            value: v.id,
                            child: Text('${v.plateNumber} · ${v.model} (${v.capacity} seats)'),
                          )),
                    ],
                    onChanged: (v) => setDialogState(() => selectedVehicleId = v),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _fieldLabel('Pickup Stops & Stations'),
                      Text('${stops.length} stops', style: AbmType.tiny),
                    ],
                  ),
                  const SizedBox(height: AbmTokens.s8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: newStopCtrl,
                          style: AbmType.body,
                          onSubmitted: (val) {
                            if (val.trim().isNotEmpty) {
                              setDialogState(() {
                                stops.add(val.trim());
                                newStopCtrl.clear();
                              });
                            }
                          },
                          decoration: _fleetFieldDecoration(hint: 'Add a pickup stop...', icon: LucideIcons.mapPin),
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      AbmIconButton(
                        icon: LucideIcons.plus,
                        tooltip: 'Add stop',
                        onTap: () {
                          if (newStopCtrl.text.trim().isNotEmpty) {
                            setDialogState(() {
                              stops.add(newStopCtrl.text.trim());
                              newStopCtrl.clear();
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  if (stops.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AbmTokens.s12),
                      decoration: BoxDecoration(
                        color: AbmTokens.fill,
                        borderRadius: AbmTokens.br8,
                        border: Border.all(color: AbmTokens.hairline),
                      ),
                      child: Text('No stops added yet. Type a stop name above and tap + to add.',
                          style: AbmType.secondary),
                    )
                  else
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s8,
                      children: stops.asMap().entries.map((entry) {
                        final index = entry.key;
                        final stop = entry.value;
                        return _StopChip(
                          index: index,
                          label: stop,
                          onDelete: () => setDialogState(() => stops.removeAt(index)),
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
          actions: [
            AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
            AbmButton(
              label: existing == null ? 'Create Route' : 'Save Changes',
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Please enter a route name')),
                  );
                  return;
                }

                final route = RouteModel(
                  id: existing?.id ?? '',
                  name: name,
                  pickupPoints: stops,
                  instituteId: ref.read(selectedInstituteProvider).id,
                  isActive: true,
                  assignedVehicleId: selectedVehicleId,
                );

                final ctrl = ref.read(fleetManagementControllerProvider.notifier);
                try {
                  if (existing == null) {
                    await ctrl.addRoute(route);
                  } else {
                    await ctrl.updateRoute(route);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) {
                    String errMsg = friendlyErrorMessage(e);
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(errMsg)));
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Assign Student Dialog ───────────────────────────────────────────────────
  void _showAssignStudentDialog() {
    showDialog(
      context: context,
      builder: (ctx) => const _AssignStudentDialog(),
    );
  }
}

// ── Tab 1: Vehicles List & Cards ──────────────────────────────────────────────
class _VehiclesListTab extends ConsumerStatefulWidget {
  const _VehiclesListTab({required this.onAdd});
  final VoidCallback onAdd;

  @override
  ConsumerState<_VehiclesListTab> createState() => _VehiclesListTabState();
}

class _VehiclesListTabState extends ConsumerState<_VehiclesListTab> {
  String _search = '';
  String _filter = 'All'; // 'All', 'Assigned', 'Unassigned'

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(transportVehiclesProvider);
    final driversAsync = ref.watch(transportDriversProvider);
    final routesAsync = ref.watch(transportRoutesProvider);
    final assignmentsAsync = ref.watch(transportAssignmentsProvider);

    return vehiclesAsync.when(
      loading: () => const AbmListSkeleton(),
      error: (e, _) => AbmError(
        message: friendlyErrorMessage(e),
        onRetry: () => ref.invalidate(transportVehiclesProvider),
      ),
      data: (vehicles) {
        if (vehicles.isEmpty) {
          return AbmEmpty(
            icon: LucideIcons.bus,
            title: 'No vehicles in the fleet yet',
            message: 'Register your madrasa buses, vans, and contracted transport vehicles.',
            actionLabel: 'Add First Vehicle',
            onAction: widget.onAdd,
          );
        }

        final drivers = driversAsync.valueOrNull ?? [];
        final routes = routesAsync.valueOrNull ?? [];
        final assignments = assignmentsAsync.valueOrNull ?? [];

        final filtered = vehicles.where((v) {
          final matchesSearch = _search.isEmpty ||
              v.plateNumber.toLowerCase().contains(_search.toLowerCase()) ||
              v.model.toLowerCase().contains(_search.toLowerCase());
          final hasDriver = v.driverId != null && v.driverId!.isNotEmpty;
          final matchesFilter = switch (_filter) {
            'Assigned' => hasDriver,
            'Unassigned' => !hasDriver,
            _ => true,
          };
          return matchesSearch && matchesFilter;
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s32),
          children: [
            // Filter and Search Toolbar
            _FleetSearchField(
              hint: 'Search by plate number or model...',
              onChanged: (v) => setState(() => _search = v.trim()),
            ),
            const SizedBox(height: AbmTokens.s12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  AbmChip(label: 'All', selected: _filter == 'All', onTap: () => setState(() => _filter = 'All')),
                  const SizedBox(width: AbmTokens.s8),
                  AbmChip(label: 'With Driver', selected: _filter == 'Assigned', onTap: () => setState(() => _filter = 'Assigned')),
                  const SizedBox(width: AbmTokens.s8),
                  AbmChip(label: 'No Driver', selected: _filter == 'Unassigned', onTap: () => setState(() => _filter = 'Unassigned')),
                ],
              ),
            ),
            const SizedBox(height: AbmTokens.s16),

            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: AbmTokens.s32),
                child: AbmEmpty(
                  icon: LucideIcons.search,
                  title: 'No vehicles match your search filter',
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 700;
                  if (isWide) {
                    return Wrap(
                      spacing: AbmTokens.s16,
                      runSpacing: AbmTokens.s16,
                      children: filtered.map((v) {
                        return SizedBox(
                          width: (constraints.maxWidth - AbmTokens.s16) / 2,
                          child: _buildVehicleCard(context, ref, v, drivers, routes, assignments),
                        );
                      }).toList(),
                    );
                  }
                  return Column(
                    children: filtered.map((v) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AbmTokens.s12),
                        child: _buildVehicleCard(context, ref, v, drivers, routes, assignments),
                      );
                    }).toList(),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildVehicleCard(
    BuildContext context,
    WidgetRef ref,
    VehicleModel v,
    List<DriverModel> drivers,
    List<RouteModel> routes,
    List<Map<String, dynamic>> assignments,
  ) {
    final assignedDriver = drivers.where((d) => d.id == v.driverId).firstOrNull;
    final assignedRoute = routes.where((r) => r.assignedVehicleId == v.id).firstOrNull;

    // Count students assigned to the route using this vehicle
    int studentCount = 0;
    if (assignedRoute != null) {
      studentCount = assignments.where((a) {
        final rId = (a['routeId'] is Map ? a['routeId']['_id'] : a['routeId'])?.toString();
        return rId == assignedRoute.id;
      }).length;
    }

    final occupancyRate = v.capacity > 0 ? (studentCount / v.capacity).clamp(0.0, 1.0) : 0.0;
    final isFull = studentCount >= v.capacity && v.capacity > 0;
    final seatColor = isFull ? AbmTokens.danger : AbmTokens.success;

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Plate badge + Model + Options
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Plate badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AbmTokens.s4),
                decoration: BoxDecoration(
                  color: AbmTokens.fill,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.hairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.bus, size: 14, color: _vehicleAccent),
                    const SizedBox(width: AbmTokens.s4),
                    Text(
                      v.plateNumber.toUpperCase(),
                      style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.model, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${v.capacity} passenger seats', style: AbmType.secondary),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
                shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
                color: AbmTokens.canvas,
                onSelected: (action) {
                  if (action == 'edit') {
                    final parent = context.findAncestorStateOfType<_FleetManagementScreenState>();
                    parent?._showVehicleDialog(v);
                  } else if (action == 'assign') {
                    _showAssignDriverDialog(context, ref, v, drivers);
                  } else if (action == 'delete') {
                    _confirmDeleteVehicle(context, ref, v);
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(value: 'assign', child: Text('Assign Driver', style: AbmType.body)),
                  PopupMenuItem(value: 'edit', child: Text('Edit Vehicle', style: AbmType.body)),
                  PopupMenuItem(value: 'delete', child: Text('Delete', style: AbmType.body.copyWith(color: AbmTokens.danger))),
                ],
              ),
            ],
          ),

          const SizedBox(height: AbmTokens.s12),
          const AbmHairline(),
          const SizedBox(height: AbmTokens.s12),

          // Driver status row
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: assignedDriver != null ? _driverAccent.withValues(alpha: 0.12) : AbmTokens.fill,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        assignedDriver != null ? LucideIcons.userCheck : LucideIcons.userX,
                        size: 14,
                        color: assignedDriver != null ? _driverAccent : AbmTokens.muted,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Assigned Driver', style: AbmType.tiny),
                          Text(
                            assignedDriver?.fullName ?? 'No driver assigned',
                            style: AbmType.tiny.copyWith(
                              fontWeight: FontWeight.w600,
                              color: assignedDriver != null ? AbmTokens.ink : AbmTokens.warning,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              AbmButton(
                label: assignedDriver == null ? 'Assign' : 'Change',
                kind: AbmButtonKind.text,
                icon: LucideIcons.userCheck,
                onPressed: () => _showAssignDriverDialog(context, ref, v, drivers),
              ),
            ],
          ),

          const SizedBox(height: AbmTokens.s8),

          // Route info and Occupancy progress
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br8,
              border: Border.all(color: AbmTokens.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        children: [
                          const Icon(LucideIcons.mapPin, size: 14, color: _routeAccent),
                          const SizedBox(width: AbmTokens.s4),
                          Flexible(
                            child: Text(
                              assignedRoute != null ? assignedRoute.name : 'Not assigned to route',
                              style: AbmType.tiny.copyWith(
                                fontWeight: FontWeight.w600,
                                color: assignedRoute != null ? AbmTokens.ink : AbmTokens.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                      decoration: BoxDecoration(
                        color: seatColor.withValues(alpha: 0.12),
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Text(
                        '$studentCount / ${v.capacity} Seats',
                        style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: seatColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s8),
                ClipRRect(
                  borderRadius: AbmTokens.brFull,
                  child: LinearProgressIndicator(
                    value: occupancyRate,
                    minHeight: 6,
                    backgroundColor: AbmTokens.hairline,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isFull ? AbmTokens.danger : (occupancyRate > 0.8 ? AbmTokens.warning : AbmTokens.brand),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showAssignDriverDialog(BuildContext context, WidgetRef ref, VehicleModel vehicle, List<DriverModel> drivers) {
    String? selectedId = vehicle.driverId;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
          title: Text('Assign Driver to ${vehicle.plateNumber}', style: AbmType.section),
          content: DropdownButtonFormField<String?>(
            initialValue: selectedId,
            style: AbmType.body,
            dropdownColor: AbmTokens.canvas,
            decoration: _fleetFieldDecoration(label: 'Select Driver', icon: LucideIcons.userCheck),
            items: [
              const DropdownMenuItem(value: null, child: Text('No Driver (Unassign)')),
              ...drivers.map((d) => DropdownMenuItem(value: d.id, child: Text('${d.fullName} (${d.phone})'))),
            ],
            onChanged: (v) => setDialogState(() => selectedId = v),
          ),
          actions: [
            AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
            AbmButton(
              label: 'Save Driver Assignment',
              onPressed: () async {
                try {
                  await ref.read(fleetManagementControllerProvider.notifier).assignDriverToVehicle(vehicle.id, selectedId);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteVehicle(BuildContext context, WidgetRef ref, VehicleModel v) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
        title: Text('Delete Vehicle?', style: AbmType.section),
        content: Text(
          'Are you sure you want to delete vehicle "${v.plateNumber}" (${v.model})? Routes using this vehicle will become unassigned.',
          style: AbmType.body,
        ),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          AbmButton(
            label: 'Delete',
            danger: true,
            onPressed: () async {
              try {
                await ref.read(fleetManagementControllerProvider.notifier).deleteVehicle(v.id);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

// ── Tab 2: Drivers List & Profiles ────────────────────────────────────────────
class _DriversListTab extends ConsumerStatefulWidget {
  const _DriversListTab({required this.onAdd});
  final VoidCallback onAdd;

  @override
  ConsumerState<_DriversListTab> createState() => _DriversListTabState();
}

class _DriversListTabState extends ConsumerState<_DriversListTab> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final driversAsync = ref.watch(transportDriversProvider);
    final vehiclesAsync = ref.watch(transportVehiclesProvider);

    return driversAsync.when(
      loading: () => const AbmListSkeleton(),
      error: (e, _) => AbmError(
        message: friendlyErrorMessage(e),
        onRetry: () => ref.invalidate(transportDriversProvider),
      ),
      data: (drivers) {
        if (drivers.isEmpty) {
          return AbmEmpty(
            icon: LucideIcons.userCheck,
            title: 'No registered drivers yet',
            message: 'Add drivers with valid licensing and contact info to assign them to your fleet.',
            actionLabel: 'Register First Driver',
            onAction: widget.onAdd,
          );
        }

        final vehicles = vehiclesAsync.valueOrNull ?? [];
        final filtered = drivers.where((d) {
          return _search.isEmpty ||
              d.fullName.toLowerCase().contains(_search.toLowerCase()) ||
              d.phone.toLowerCase().contains(_search.toLowerCase()) ||
              d.licenseNumber.toLowerCase().contains(_search.toLowerCase());
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s32),
          children: [
            _FleetSearchField(
              hint: 'Search drivers by name, phone, or license number...',
              onChanged: (v) => setState(() => _search = v.trim()),
            ),
            const SizedBox(height: AbmTokens.s16),

            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: AbmTokens.s32),
                child: AbmEmpty(
                  icon: LucideIcons.search,
                  title: 'No drivers match your search',
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 700;
                  if (isWide) {
                    return Wrap(
                      spacing: AbmTokens.s16,
                      runSpacing: AbmTokens.s16,
                      children: filtered.map((d) {
                        return SizedBox(
                          width: (constraints.maxWidth - AbmTokens.s16) / 2,
                          child: _buildDriverCard(context, ref, d, vehicles),
                        );
                      }).toList(),
                    );
                  }
                  return Column(
                    children: filtered.map((d) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AbmTokens.s12),
                        child: _buildDriverCard(context, ref, d, vehicles),
                      );
                    }).toList(),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildDriverCard(BuildContext context, WidgetRef ref, DriverModel d, List<VehicleModel> vehicles) {
    final assignedVehicle = vehicles.where((v) => v.driverId == d.id).firstOrNull;

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AbmAvatar(name: d.fullName, radius: 22, tint: _driverAccent),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.fullName, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(LucideIcons.shieldCheck, size: 13, color: AbmTokens.muted),
                        const SizedBox(width: AbmTokens.s4),
                        Flexible(
                          child: Text('License: ${d.licenseNumber}',
                              style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
                shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
                color: AbmTokens.canvas,
                onSelected: (action) {
                  if (action == 'edit') {
                    final parent = context.findAncestorStateOfType<_FleetManagementScreenState>();
                    parent?._showDriverDialog(d);
                  } else if (action == 'delete') {
                    _confirmDeleteDriver(context, ref, d);
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(value: 'edit', child: Text('Edit Profile', style: AbmType.body)),
                  PopupMenuItem(value: 'delete', child: Text('Delete', style: AbmType.body.copyWith(color: AbmTokens.danger))),
                ],
              ),
            ],
          ),

          const SizedBox(height: AbmTokens.s12),
          const AbmHairline(),
          const SizedBox(height: AbmTokens.s12),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Phone with copy button
              AbmPressable(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: d.phone));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Phone ${d.phone} copied to clipboard')),
                  );
                },
                borderRadius: AbmTokens.br8,
                semanticLabel: 'Copy phone ${d.phone}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4, vertical: AbmTokens.s4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.phone, size: 14, color: AbmTokens.brand),
                      const SizedBox(width: AbmTokens.s4),
                      Text(d.phone, style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                      const SizedBox(width: AbmTokens.s4),
                      const Icon(LucideIcons.copy, size: 12, color: AbmTokens.muted),
                    ],
                  ),
                ),
              ),

              // Duty status pill
              AbmStatusPill(
                label: assignedVehicle != null ? 'Bus: ${assignedVehicle.plateNumber}' : 'Standby Driver',
                color: assignedVehicle != null ? AbmTokens.success : AbmTokens.warning,
                icon: assignedVehicle != null ? LucideIcons.bus : LucideIcons.coffee,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmDeleteDriver(BuildContext context, WidgetRef ref, DriverModel d) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
        title: Text('Delete Driver?', style: AbmType.section),
        content: Text(
          'Delete driver "${d.fullName}"? Any vehicle currently driven by this driver will be unassigned.',
          style: AbmType.body,
        ),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          AbmButton(
            label: 'Delete',
            danger: true,
            onPressed: () async {
              try {
                await ref.read(fleetManagementControllerProvider.notifier).deleteDriver(d.id);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

// ── Tab 3: Routes List & Stops ────────────────────────────────────────────────
class _RoutesListTab extends ConsumerStatefulWidget {
  const _RoutesListTab({required this.onAdd});
  final VoidCallback onAdd;

  @override
  ConsumerState<_RoutesListTab> createState() => _RoutesListTabState();
}

class _RoutesListTabState extends ConsumerState<_RoutesListTab> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final routesAsync = ref.watch(transportRoutesProvider);
    final vehiclesAsync = ref.watch(transportVehiclesProvider);
    final driversAsync = ref.watch(transportDriversProvider);
    final assignmentsAsync = ref.watch(transportAssignmentsProvider);

    return routesAsync.when(
      loading: () => const AbmListSkeleton(),
      error: (e, _) => AbmError(
        message: friendlyErrorMessage(e),
        onRetry: () => ref.invalidate(transportRoutesProvider),
      ),
      data: (routes) {
        if (routes.isEmpty) {
          return AbmEmpty(
            icon: LucideIcons.mapPin,
            title: 'No routes created yet',
            message: 'Map out pickup points, neighborhoods, and assign buses to regular student routes.',
            actionLabel: 'Create First Route',
            onAction: widget.onAdd,
          );
        }

        final vehicles = vehiclesAsync.valueOrNull ?? [];
        final drivers = driversAsync.valueOrNull ?? [];
        final assignments = assignmentsAsync.valueOrNull ?? [];

        final filtered = routes.where((r) {
          return _search.isEmpty ||
              r.name.toLowerCase().contains(_search.toLowerCase()) ||
              r.pickupPoints.any((p) => p.toLowerCase().contains(_search.toLowerCase()));
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s32),
          children: [
            _FleetSearchField(
              hint: 'Search routes or pickup stations...',
              onChanged: (v) => setState(() => _search = v.trim()),
            ),
            const SizedBox(height: AbmTokens.s16),

            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: AbmTokens.s32),
                child: AbmEmpty(
                  icon: LucideIcons.search,
                  title: 'No routes match your search',
                ),
              )
            else
              Column(
                children: filtered.map((r) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AbmTokens.s12),
                    child: _buildRouteCard(context, ref, r, vehicles, drivers, assignments),
                  );
                }).toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildRouteCard(
    BuildContext context,
    WidgetRef ref,
    RouteModel r,
    List<VehicleModel> vehicles,
    List<DriverModel> drivers,
    List<Map<String, dynamic>> assignments,
  ) {
    final assignedVehicle = vehicles.where((v) => v.id == r.assignedVehicleId).firstOrNull;
    final assignedDriver = assignedVehicle != null
        ? drivers.where((d) => d.id == assignedVehicle.driverId).firstOrNull
        : null;

    final studentCount = assignments.where((a) {
      final rId = (a['routeId'] is Map ? a['routeId']['_id'] : a['routeId'])?.toString();
      return rId == r.id;
    }).length;

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _routeAccent.withValues(alpha: 0.12),
                  borderRadius: AbmTokens.br12,
                ),
                child: const Icon(LucideIcons.navigation, color: _routeAccent, size: 20),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: AbmType.name),
                    Text('${r.pickupPoints.length} pickup points registered', style: AbmType.secondary),
                  ],
                ),
              ),
              // Student count badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AbmTokens.s4),
                decoration: BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.users, size: 14, color: AbmTokens.brand),
                    const SizedBox(width: AbmTokens.s4),
                    Text('$studentCount Students',
                        style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.brand)),
                  ],
                ),
              ),
              const SizedBox(width: AbmTokens.s8),
              PopupMenuButton<String>(
                icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
                shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
                color: AbmTokens.canvas,
                onSelected: (action) {
                  if (action == 'edit') {
                    final parent = context.findAncestorStateOfType<_FleetManagementScreenState>();
                    parent?._showRouteDialog(r);
                  } else if (action == 'assign') {
                    _showAssignVehicleDialog(context, ref, r, vehicles);
                  } else if (action == 'delete') {
                    _confirmDeleteRoute(context, ref, r);
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(value: 'assign', child: Text('Assign Vehicle', style: AbmType.body)),
                  PopupMenuItem(value: 'edit', child: Text('Edit Route', style: AbmType.body)),
                  PopupMenuItem(value: 'delete', child: Text('Delete Route', style: AbmType.body.copyWith(color: AbmTokens.danger))),
                ],
              ),
            ],
          ),

          const SizedBox(height: AbmTokens.s12),

          // Vehicle & Driver Info Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
            decoration: BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br8,
              border: Border.all(color: AbmTokens.hairline),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.bus, size: 16, color: _driverAccent),
                const SizedBox(width: AbmTokens.s8),
                Expanded(
                  child: Text(
                    assignedVehicle != null
                        ? '${assignedVehicle.plateNumber} (${assignedVehicle.model}) · Driver: ${assignedDriver?.fullName ?? "Unassigned"}'
                        : 'No bus assigned to this route',
                    style: AbmType.tiny.copyWith(
                      fontWeight: FontWeight.w600,
                      color: assignedVehicle != null ? AbmTokens.ink : AbmTokens.warning,
                    ),
                  ),
                ),
                AbmButton(
                  label: assignedVehicle == null ? 'Assign Bus' : 'Change',
                  kind: AbmButtonKind.text,
                  icon: LucideIcons.bus,
                  onPressed: () => _showAssignVehicleDialog(context, ref, r, vehicles),
                ),
              ],
            ),
          ),

          const SizedBox(height: AbmTokens.s12),

          // Pickup points timeline / chips
          if (r.pickupPoints.isNotEmpty) ...[
            Text('Pickup Stations Sequence:',
                style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.muted)),
            const SizedBox(height: AbmTokens.s8),
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (int i = 0; i < r.pickupPoints.length; i++) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                    decoration: BoxDecoration(
                      color: AbmTokens.canvas,
                      borderRadius: AbmTokens.br8,
                      border: Border.all(color: AbmTokens.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 16,
                          height: 16,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _routeAccent.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Text('${i + 1}',
                              style: AbmType.tiny.copyWith(color: _routeAccent, fontWeight: FontWeight.w700, height: 1)),
                        ),
                        const SizedBox(width: AbmTokens.s4),
                        Text(r.pickupPoints[i], style: AbmType.tiny.copyWith(color: AbmTokens.ink)),
                      ],
                    ),
                  ),
                  if (i < r.pickupPoints.length - 1)
                    const Icon(LucideIcons.arrowRight, size: 12, color: AbmTokens.muted),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _showAssignVehicleDialog(BuildContext context, WidgetRef ref, RouteModel route, List<VehicleModel> vehicles) {
    String? selectedId = route.assignedVehicleId;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
          title: Text('Assign Bus to ${route.name}', style: AbmType.section),
          content: DropdownButtonFormField<String?>(
            initialValue: selectedId,
            style: AbmType.body,
            dropdownColor: AbmTokens.canvas,
            decoration: _fleetFieldDecoration(label: 'Select Vehicle', icon: LucideIcons.bus),
            items: [
              const DropdownMenuItem(value: null, child: Text('No Vehicle (Unassigned)')),
              ...vehicles.map((v) => DropdownMenuItem(
                    value: v.id,
                    child: Text('${v.plateNumber} · ${v.model} (${v.capacity} seats)'),
                  )),
            ],
            onChanged: (v) => setDialogState(() => selectedId = v),
          ),
          actions: [
            AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
            AbmButton(
              label: 'Save Vehicle Assignment',
              onPressed: () async {
                try {
                  await ref.read(fleetManagementControllerProvider.notifier).assignVehicleToRoute(route.id, selectedId);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteRoute(BuildContext context, WidgetRef ref, RouteModel r) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
        title: Text('Delete Route?', style: AbmType.section),
        content: Text(
          'Delete route "${r.name}"? All student transit assignments under this route will be removed.',
          style: AbmType.body,
        ),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          AbmButton(
            label: 'Delete',
            danger: true,
            onPressed: () async {
              try {
                await ref.read(fleetManagementControllerProvider.notifier).deleteRoute(r.id);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

// ── Tab 4: Student Transport Roster ───────────────────────────────────────────
class _StudentAssignmentListTab extends ConsumerStatefulWidget {
  const _StudentAssignmentListTab({required this.onAssign});
  final VoidCallback onAssign;

  @override
  ConsumerState<_StudentAssignmentListTab> createState() => _StudentAssignmentListTabState();
}

class _StudentAssignmentListTabState extends ConsumerState<_StudentAssignmentListTab> {
  String _search = '';
  String? _selectedRouteId;

  @override
  Widget build(BuildContext context) {
    final assignmentsAsync = ref.watch(transportAssignmentsProvider);
    final routesAsync = ref.watch(transportRoutesProvider);

    return assignmentsAsync.when(
      loading: () => const AbmListSkeleton(),
      error: (e, _) => AbmError(
        message: friendlyErrorMessage(e),
        onRetry: () => ref.invalidate(transportAssignmentsProvider),
      ),
      data: (assignments) {
        if (assignments.isEmpty) {
          return AbmEmpty(
            icon: LucideIcons.users,
            title: 'No students assigned to transport',
            message: 'Assign registered students who requested transportation to designated routes.',
            actionLabel: 'Assign Student to Route',
            onAction: widget.onAssign,
          );
        }

        final routes = routesAsync.valueOrNull ?? [];

        final filtered = assignments.where((a) {
          final student = a['studentId'] as Map<String, dynamic>?;
          final name = student?['fullName'] as String? ?? '';
          final admNo = student?['studentId'] as String? ?? '';
          final grade = student?['grade'] as String? ?? '';
          final rId = (a['routeId'] is Map ? a['routeId']['_id'] : a['routeId'])?.toString();

          final matchesSearch = _search.isEmpty ||
              name.toLowerCase().contains(_search.toLowerCase()) ||
              admNo.toLowerCase().contains(_search.toLowerCase()) ||
              grade.toLowerCase().contains(_search.toLowerCase());
          final matchesRoute = _selectedRouteId == null || rId == _selectedRouteId;

          return matchesSearch && matchesRoute;
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s32),
          children: [
            // Filter Toolbar
            Row(
              children: [
                Expanded(
                  child: _FleetSearchField(
                    hint: 'Search by student name, admission number, or grade...',
                    onChanged: (v) => setState(() => _search = v.trim()),
                  ),
                ),
                const SizedBox(width: AbmTokens.s12),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _selectedRouteId,
                    style: AbmType.body,
                    dropdownColor: AbmTokens.canvas,
                    decoration: _fleetFieldDecoration(),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('All Routes')),
                      ...routes.map((r) => DropdownMenuItem(value: r.id, child: Text(r.name, overflow: TextOverflow.ellipsis))),
                    ],
                    onChanged: (v) => setState(() => _selectedRouteId = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AbmTokens.s16),

            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: AbmTokens.s32),
                child: AbmEmpty(
                  icon: LucideIcons.search,
                  title: 'No students match your filter criteria',
                ),
              )
            else
              Column(
                children: filtered.map((a) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AbmTokens.s8),
                    child: _buildStudentRow(context, ref, a, routes),
                  );
                }).toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildStudentRow(BuildContext context, WidgetRef ref, Map<String, dynamic> a, List<RouteModel> routes) {
    final student = a['studentId'] as Map<String, dynamic>?;
    final name = student?['fullName'] as String? ?? 'Unknown Student';
    final admNo = student?['studentId'] as String? ?? '';
    final grade = student?['grade'] as String? ?? '';
    final studentId = student?['_id'] as String?;

    // Route resolution
    final routeData = a['routeId'];
    String routeName = 'Unassigned Route';
    String? busPlate;

    if (routeData is Map) {
      routeName = routeData['name'] as String? ?? 'Route';
      final vData = routeData['assignedVehicle'];
      if (vData is Map) {
        busPlate = vData['plateNumber'] as String?;
      }
    } else if (routeData != null) {
      final rModel = routes.where((r) => r.id == routeData.toString()).firstOrNull;
      if (rModel != null) routeName = rModel.name;
    }

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
      child: Row(
        children: [
          AbmAvatar(name: name, radius: 20, tint: AbmTokens.brand),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (admNo.isNotEmpty) ...[
                      Text('Adm: $admNo', style: AbmType.secondary),
                      Text(' · ', style: AbmType.secondary),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 1),
                      decoration: BoxDecoration(
                        color: AbmTokens.fill,
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Text(grade.isNotEmpty ? grade : 'Grade N/A',
                          style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Route and bus info badge
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AbmTokens.s4),
                decoration: BoxDecoration(
                  color: _routeAccent.withValues(alpha: 0.12),
                  borderRadius: AbmTokens.br8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.mapPin, size: 12, color: _routeAccent),
                    const SizedBox(width: AbmTokens.s4),
                    Text(routeName, style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: _routeAccent)),
                  ],
                ),
              ),
              if (busPlate != null) ...[
                const SizedBox(height: 3),
                Text('Bus: $busPlate', style: AbmType.tiny),
              ],
            ],
          ),
          const SizedBox(width: AbmTokens.s8),
          AbmIconButton(
            icon: LucideIcons.userMinus,
            tooltip: 'Remove from transport',
            color: AbmTokens.danger,
            onTap: () {
              if (studentId != null) {
                _confirmRemoveStudent(context, ref, studentId, name);
              }
            },
          ),
        ],
      ),
    );
  }

  void _confirmRemoveStudent(BuildContext context, WidgetRef ref, String studentId, String studentName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
        title: Text('Remove Student from Transport?', style: AbmType.section),
        content: Text('Remove "$studentName" from their assigned transport route?', style: AbmType.body),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          AbmButton(
            label: 'Remove',
            danger: true,
            onPressed: () async {
              try {
                await ref.read(fleetManagementControllerProvider.notifier).removeStudent(studentId);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

// ── Shared Assign Student Dialog ──────────────────────────────────────────────
class _AssignStudentDialog extends ConsumerWidget {
  const _AssignStudentDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final studentsAsync = ref.watch(unassignedTransportStudentsProvider);
    final routesAsync = ref.watch(transportRoutesProvider);
    String? selectedStudentId;
    String? selectedRouteId;
    String? selectedClass;

    return StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AbmTokens.s8),
              decoration: BoxDecoration(
                color: AbmTokens.brandSoft,
                borderRadius: AbmTokens.br8,
              ),
              child: const Icon(LucideIcons.userPlus, color: AbmTokens.brand, size: 20),
            ),
            const SizedBox(width: AbmTokens.s12),
            Text('Assign Student to Route', style: AbmType.section),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('1. Filter & Select Student'),
              const SizedBox(height: AbmTokens.s8),
              studentsAsync.when(
                loading: () => const Center(child: Padding(padding: EdgeInsets.all(AbmTokens.s12), child: CircularProgressIndicator())),
                error: (e, _) => Text(friendlyErrorMessage(e), style: AbmType.secondary),
                data: (allStudents) {
                  if (allStudents.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(AbmTokens.s12),
                      decoration: BoxDecoration(
                        color: AbmTokens.warningSoft,
                        borderRadius: AbmTokens.br8,
                        border: Border.all(color: AbmTokens.warning.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.info, color: AbmTokens.warning, size: 18),
                          const SizedBox(width: AbmTokens.s8),
                          Expanded(
                            child: Text(
                              'All students who requested transportation have already been assigned to routes.',
                              style: AbmType.secondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final classes = allStudents.map((s) => s['grade'] as String? ?? 'Unknown').toSet().toList()..sort();
                  final filteredStudents = selectedClass == null
                      ? allStudents
                      : allStudents.where((s) => (s['grade'] as String? ?? 'Unknown') == selectedClass).toList();

                  if (selectedStudentId != null && !filteredStudents.any((s) => s['_id'] == selectedStudentId)) {
                    selectedStudentId = null;
                  }

                  return Column(
                    children: [
                      DropdownButtonFormField<String?>(
                        initialValue: selectedClass,
                        style: AbmType.body,
                        dropdownColor: AbmTokens.canvas,
                        decoration: _fleetFieldDecoration(label: 'Filter by Class/Grade', icon: LucideIcons.filter),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('All Enrolled Classes')),
                          ...classes.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                        ],
                        onChanged: (v) => setState(() {
                          selectedClass = v;
                          selectedStudentId = null;
                        }),
                      ),
                      const SizedBox(height: AbmTokens.s8),
                      DropdownButtonFormField<String?>(
                        initialValue: selectedStudentId,
                        style: AbmType.body,
                        dropdownColor: AbmTokens.canvas,
                        decoration: _fleetFieldDecoration(label: 'Select Student *', icon: LucideIcons.user),
                        items: filteredStudents.map((s) {
                          final id = s['_id'] as String;
                          final name = s['fullName'] as String? ?? 'Unknown';
                          final admNo = s['studentId'] as String? ?? '';
                          final grade = s['grade'] as String? ?? '';
                          return DropdownMenuItem<String?>(
                            value: id,
                            child: Text('$name · $admNo ($grade)', overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: (v) => setState(() => selectedStudentId = v),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AbmTokens.s16),
              _fieldLabel('2. Select Destination Route'),
              const SizedBox(height: AbmTokens.s8),
              routesAsync.when(
                loading: () => const Center(child: Padding(padding: EdgeInsets.all(AbmTokens.s12), child: CircularProgressIndicator())),
                error: (e, _) => Text(friendlyErrorMessage(e), style: AbmType.secondary),
                data: (routes) {
                  if (routes.isEmpty) {
                    return Text('No routes created yet. Create a route first.',
                        style: AbmType.secondary.copyWith(color: AbmTokens.danger));
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: selectedRouteId,
                    style: AbmType.body,
                    dropdownColor: AbmTokens.canvas,
                    decoration: _fleetFieldDecoration(label: 'Transit Route *', icon: LucideIcons.mapPin),
                    items: routes.map((r) {
                      return DropdownMenuItem(value: r.id, child: Text('${r.name} (${r.pickupPoints.length} stops)'));
                    }).toList(),
                    onChanged: (v) => setState(() => selectedRouteId = v),
                  );
                },
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          AbmButton(
            label: 'Confirm Assignment',
            onPressed: selectedStudentId != null && selectedRouteId != null
                ? () async {
                    try {
                      await ref.read(fleetManagementControllerProvider.notifier).assignStudent(
                            studentId: selectedStudentId!,
                            routeId: selectedRouteId!,
                            instituteId: ref.read(selectedInstituteProvider).id,
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted) {
                        String errMsg = friendlyErrorMessage(e);
                        if (e is DioException) {
                          final responseData = e.response?.data;
                          if (responseData is Map && responseData['message'] != null) {
                            errMsg = responseData['message'].toString();
                          }
                        }
                        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(errMsg)));
                      }
                    }
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

// ── UI Helpers & Subwidgets ───────────────────────────────────────────────────

/// Token search field used across the fleet tabs.
class _FleetSearchField extends StatelessWidget {
  const _FleetSearchField({required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      child: TextField(
        onChanged: onChanged,
        style: AbmType.body,
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: AbmType.secondary,
          prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: 12),
        ),
      ),
    );
  }
}

/// A numbered, deletable pickup-stop chip for the route dialog.
class _StopChip extends StatelessWidget {
  const _StopChip({required this.index, required this.label, required this.onDelete});
  final int index;
  final String label;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br8,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AbmTokens.brandSoft,
              shape: BoxShape.circle,
            ),
            child: Text('${index + 1}',
                style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700, height: 1)),
          ),
          const SizedBox(width: AbmTokens.s8),
          Text(label, style: AbmType.tiny.copyWith(color: AbmTokens.ink)),
          const SizedBox(width: AbmTokens.s4),
          GestureDetector(
            onTap: onDelete,
            child: const Icon(LucideIcons.x, size: 14, color: AbmTokens.muted),
          ),
        ],
      ),
    );
  }
}

class _FleetKpiCard extends StatelessWidget {
  const _FleetKpiCard({
    required this.title,
    required this.value,
    required this.subtext,
    required this.icon,
    required this.color,
    required this.badge,
  });

  final String title;
  final String value;
  final String subtext;
  final IconData icon;
  final Color color;
  final String badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
                child: Icon(icon, color: color, size: 16),
              ),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: AbmTokens.brFull),
                  child: Text(badge,
                      style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w700),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Text(value, style: AbmType.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(title, style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 1),
          Text(subtext, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _TabCounterBadge extends StatelessWidget {
  const _TabCounterBadge({required this.count, required this.isSelected});
  final int count;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
      decoration: BoxDecoration(
        color: isSelected ? AbmTokens.onBrand.withValues(alpha: 0.25) : AbmTokens.fill,
        borderRadius: AbmTokens.brFull,
      ),
      child: Text(
        '$count',
        style: AbmType.tiny.copyWith(
          fontWeight: FontWeight.w700,
          color: isSelected ? AbmTokens.onBrand : AbmTokens.muted,
        ),
      ),
    );
  }
}
