import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Admin: location-restricted teacher attendance. Teachers can only mark their
/// self check-in when inside the perimeter set here.
class AttendanceGeofenceScreen extends ConsumerStatefulWidget {
  const AttendanceGeofenceScreen({super.key});

  @override
  ConsumerState<AttendanceGeofenceScreen> createState() => _AttendanceGeofenceScreenState();
}

class _AttendanceGeofenceScreenState extends ConsumerState<AttendanceGeofenceScreen> {
  final _mapsCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController(text: '200');
  bool _enabled = false;
  bool _loading = true;
  bool _saving = false;
  double? _lat, _lng;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _mapsCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _radiusCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final id = ref.read(selectedInstituteProvider).id;
      final cfg = await ref.read(plannerRepositoryProvider).getAttendanceGeofence(id);
      if (!mounted) return;
      setState(() {
        _enabled = cfg['enabled'] == true;
        _lat = (cfg['latitude'] as num?)?.toDouble();
        _lng = (cfg['longitude'] as num?)?.toDouble();
        _radiusCtrl.text = '${(cfg['radiusMeters'] as num?)?.toInt() ?? 200}';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String m, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(m), backgroundColor: error ? AbmTokens.danger : null),
      );

  Future<void> _save() async {
    final radius = int.tryParse(_radiusCtrl.text.trim());
    final manualLat = double.tryParse(_latCtrl.text.trim());
    final manualLng = double.tryParse(_lngCtrl.text.trim());
    final link = _mapsCtrl.text.trim();

    setState(() => _saving = true);
    try {
      final id = ref.read(selectedInstituteProvider).id;
      final res = await ref.read(plannerRepositoryProvider).setAttendanceGeofence(
            id,
            enabled: _enabled,
            latitude: manualLat,
            longitude: manualLng,
            radiusMeters: radius,
            mapsLink: link.isEmpty ? null : link,
          );
      if (!mounted) return;
      setState(() {
        _lat = (res['latitude'] as num?)?.toDouble();
        _lng = (res['longitude'] as num?)?.toDouble();
        _enabled = res['enabled'] == true;
        _radiusCtrl.text = '${(res['radiusMeters'] as num?)?.toInt() ?? 200}';
        _mapsCtrl.clear();
        _latCtrl.clear();
        _lngCtrl.clear();
        _saving = false;
      });
      _snack('Attendance location saved');
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(friendlyErrorMessage(e), error: true);
      }
    }
  }

  InputDecoration _dec({
    String? label,
    String? hint,
    String? helper,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        isDense: true,
        filled: true,
        fillColor: AbmTokens.fill,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: const BorderSide(color: AbmTokens.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: const BorderSide(color: AbmTokens.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: const BorderSide(color: AbmTokens.brand),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hasLocation = _lat != null && _lng != null;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(title: 'Attendance Location', showBack: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AbmTokens.brand))
          : ListView(
              padding: const EdgeInsets.all(AbmTokens.s16),
              children: [
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s12),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br12,
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.mapPin, size: 18, color: AbmTokens.brand),
                      const SizedBox(width: AbmTokens.s12),
                      Expanded(
                        child: Text(
                          'When on, teachers can only mark their attendance while inside the perimeter you set here.',
                          style: AbmType.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AbmTokens.s16),
                SwitchListTile(
                  value: _enabled,
                  onChanged: _saving ? null : (v) => setState(() => _enabled = v),
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AbmTokens.brand,
                  title: Text('Restrict attendance to the madrasa location', style: AbmType.name),
                ),
                const SizedBox(height: AbmTokens.s8),
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s12),
                  decoration: BoxDecoration(
                    color: hasLocation ? AbmTokens.successSoft : AbmTokens.warningSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Row(
                    children: [
                      Icon(hasLocation ? LucideIcons.checkCircle2 : LucideIcons.alertCircle,
                          size: 16, color: hasLocation ? AbmTokens.success : AbmTokens.warning),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: Text(
                          hasLocation
                              ? 'Location set: ${_lat!.toStringAsFixed(6)}, ${_lng!.toStringAsFixed(6)}'
                              : 'No location set yet — paste a Google Maps link or enter coordinates below.',
                          style: AbmType.secondary.copyWith(color: AbmTokens.ink),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AbmTokens.s24),
                Text('Set the location', style: AbmType.name),
                const SizedBox(height: AbmTokens.s12),
                TextField(
                  controller: _mapsCtrl,
                  decoration: _dec(
                    label: 'Google Maps link',
                    hint: 'https://maps.app.goo.gl/…',
                    prefixIcon: const Icon(LucideIcons.link, size: 18),
                    suffixIcon: IconButton(
                      icon: const Icon(LucideIcons.clipboard, size: 18),
                      tooltip: 'Paste',
                      onPressed: () async {
                        final d = await Clipboard.getData(Clipboard.kTextPlain);
                        if (d?.text != null) setState(() => _mapsCtrl.text = d!.text!.trim());
                      },
                    ),
                  ),
                ),
                const SizedBox(height: AbmTokens.s8),
                Text('Paste the location the office shared on Google Maps; we read its coordinates automatically.',
                    style: AbmType.secondary),
                const SizedBox(height: AbmTokens.s16),
                Row(
                  children: [
                    const Expanded(child: Divider(color: AbmTokens.hairline)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                      child: Text('or enter manually', style: AbmType.secondary),
                    ),
                    const Expanded(child: Divider(color: AbmTokens.hairline)),
                  ],
                ),
                const SizedBox(height: AbmTokens.s16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _latCtrl,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                        decoration: _dec(label: 'Latitude'),
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s12),
                    Expanded(
                      child: TextField(
                        controller: _lngCtrl,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                        decoration: _dec(label: 'Longitude'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s16),
                TextField(
                  controller: _radiusCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _dec(
                    label: 'Allowed radius (metres)',
                    helper: 'How far from the point a teacher may be (20–5000 m).',
                    prefixIcon: const Icon(LucideIcons.circleDot, size: 18),
                  ),
                ),
                const SizedBox(height: AbmTokens.s24),
                AbmButton(
                  label: _saving ? 'Saving…' : 'Save',
                  icon: LucideIcons.save,
                  expand: true,
                  onPressed: _saving ? null : _save,
                ),
              ],
            ),
    );
  }
}
