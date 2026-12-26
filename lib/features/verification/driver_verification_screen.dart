import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../models/app_user.dart';
import '../../models/seat.dart';
import '../../providers/providers.dart';
import '../../services/verification_service.dart';
import '../../core/widgets/motion.dart';
import '../seats/vehicle_models.dart';
import '../seats/vehicle_seat_view.dart';
import 'image_slot.dart';

/// Layer 3 (drivers): licence + vehicle registration, plate, make/model,
/// colour, layout and photos. [part] limits it to 'license' (renewal) or
/// 'vehicle' (changing vehicle).
class DriverVerificationScreen extends ConsumerStatefulWidget {
  const DriverVerificationScreen({super.key, this.part});
  final String? part;

  @override
  ConsumerState<DriverVerificationScreen> createState() => _DriverVerificationScreenState();
}

class _DriverVerificationScreenState extends ConsumerState<DriverVerificationScreen> {
  final _form = GlobalKey<FormState>();
  final _licNo = TextEditingController();
  DateTime? _expiry;
  VehicleType _type = VehicleType.car;
  final _make = TextEditingController();
  final _model = TextEditingController();
  final _color = TextEditingController();
  final _plate = TextEditingController();
  int _seats = 4;
  PickedImage? _license;
  PickedImage? _regCard;
  PickedImage? _carFront;
  PickedImage? _carSide;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_licNo, _make, _model, _color, _plate]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _doLicense => widget.part != 'vehicle';
  bool get _doVehicle => widget.part != 'license';
  bool get _bike => _type == VehicleType.bike;

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      helpText: 'Licence expiry date',
      initialDate: _expiry ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: today, // an expired licence can't be submitted
      lastDate: DateTime(now.year + 15),
    );
    if (d != null) setState(() => _expiry = d);
  }

  Future<void> _submit() async {
    final me = ref.read(profileProvider).value;
    if (me == null || !_form.currentState!.validate()) return;
    if (_doLicense && (_license == null || _expiry == null)) {
      showSnack(context, 'Add your licence photo and its expiry date.');
      return;
    }
    if (_doVehicle && (_regCard == null || _carFront == null || _carSide == null)) {
      showSnack(context, 'Add the registration card and both vehicle photos.');
      return;
    }
    setState(() => _busy = true);
    try {
      final service = ref.read(verificationServiceProvider);
      if (_doLicense) {
        await service.submitLicense(
          user: me,
          front: _license!,
          number: _licNo.text,
          expiry: DateFormat('dd/MM/yyyy').format(_expiry!),
        );
      }
      if (_doVehicle) {
        await service.submitVehicle(
          user: me,
          registrationCard: _regCard!,
          photos: [_carFront!, _carSide!],
          vehicle: VehicleInfo(
            type: _type,
            make: _make.text.trim(),
            model: _model.text.trim(),
            color: _color.text.trim(),
            plate: _plate.text.trim().toUpperCase(),
            seats: _bike ? 1 : _seats,
          ),
        );
      }
      HapticFeedback.mediumImpact();
      if (mounted) {
        showSnack(context, 'Submitted for review.');
        context.pop();
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v) => (v?.trim().isEmpty ?? true) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (widget.part) {
          'license' => 'Renew licence',
          'vehicle' => 'Change vehicle',
          _ => 'Driver verification',
        }),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: EdgeInsets.symmetric(horizontal: pagePadding(context), vertical: 16),
          children: [
            if (widget.part != null) ...[
              Text(
                'You can offer new rides again once this is approved. Rides you already posted '
                'are not affected.',
                style: TextStyle(color: context.secondaryLabel),
              ),
              const SizedBox(height: 16),
            ],
            if (_doLicense) ...[
              Text('Driving licence', style: context.text.titleMedium),
              const SizedBox(height: 8),
              ImageSlot(
                label: 'Licence (front)',
                storageLabel: 'license_front',
                value: _license,
                onChanged: (v) => setState(() => _license = v),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _licNo,
                decoration: const InputDecoration(
                  labelText: 'Licence number',
                  helperText: 'Only the last 4 digits are stored — never your CNIC.',
                ),
                validator: (v) => (v?.trim().length ?? 0) < 4 ? 'Enter your licence number' : null,
              ),
              const SizedBox(height: 12),
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: const Icon(CupertinoIcons.calendar),
                  title: const Text('Expiry date'),
                  subtitle: const Text('You can offer rides until this day'),
                  trailing: Text(
                    _expiry == null ? 'Choose' : DateFormat('d MMM yyyy').format(_expiry!),
                    style: TextStyle(color: context.tint, fontSize: 15).tabularFigures,
                  ),
                  onTap: _pickExpiry,
                ),
              ),
              const SizedBox(height: 24),
            ],
            if (_doVehicle) ...[
              Text('Vehicle', style: context.text.titleMedium),
              const SizedBox(height: 8),
              CupertinoSlidingSegmentedControl<VehicleType>(
                groupValue: _type,
                children: const {
                  VehicleType.car: Padding(padding: EdgeInsets.all(8), child: Text('Car')),
                  VehicleType.bike: Padding(padding: EdgeInsets.all(8), child: Text('Motorbike')),
                },
                onValueChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _type = v ?? _type);
                },
              ),
              const SizedBox(height: 12),
              // Rebuilds with the typed colour as you fill in the form.
              ListenableBuilder(
                listenable: _color,
                builder: (_, _) => VehicleSeatView(
                  type: _type,
                  seats: {for (final id in SeatIds.layout(_type, _seats)) id: SeatFill.open},
                  bodyColor: vehicleColor(_color.text),
                  showChips: false,
                  height: 230,
                ),
              ),
              const SizedBox(height: 12),
              ImageSlot(
                label: 'Registration book / smart card',
                storageLabel: 'registration',
                value: _regCard,
                onChanged: (v) => setState(() => _regCard = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ImageSlot(
                      label: _bike ? 'Bike front (plate visible)' : 'Car front (plate visible)',
                      storageLabel: 'car_front',
                      value: _carFront,
                      aspectRatio: 1.2,
                      onChanged: (v) => setState(() => _carFront = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ImageSlot(
                      label: _bike ? 'Bike side' : 'Car side',
                      storageLabel: 'car_side',
                      value: _carSide,
                      aspectRatio: 1.2,
                      onChanged: (v) => setState(() => _carSide = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _make,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: 'Make',
                        hintText: _bike ? 'Honda' : 'Suzuki',
                      ),
                      validator: _required,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _model,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: 'Model',
                        hintText: _bike ? 'CD 70' : 'Cultus',
                      ),
                      validator: _required,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _color,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Colour', hintText: 'White'),
                      validator: _required,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _plate,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Plate',
                        hintText: 'ICT-ABC-123',
                      ),
                      validator: (v) => (v?.trim().length ?? 0) < 4 ? 'Enter the plate' : null,
                    ),
                  ),
                ],
              ),
              if (!_bike) ...[
                const SizedBox(height: 16),
                CupertinoSlidingSegmentedControl<int>(
                  groupValue: _seats,
                  children: const {
                    3: Padding(padding: EdgeInsets.all(8), child: Text('4-seater')),
                    4: Padding(padding: EdgeInsets.all(8), child: Text('5-seater')),
                  },
                  onValueChanged: (v) {
                    HapticFeedback.selectionClick();
                    setState(() => _seats = v ?? _seats);
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  'Including you',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.secondaryLabel, fontSize: 13),
                ),
              ],
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Text('Submit for review'),
            ),
          ],
        ),
      ),
    );
  }
}
