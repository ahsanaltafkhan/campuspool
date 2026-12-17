import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../models/app_user.dart';
import '../../providers/providers.dart';
import '../../services/verification_service.dart';
import 'image_slot.dart';

/// Layer 3 (drivers): licence + vehicle registration, plate, make/model,
/// colour, seats and photos.
class DriverVerificationScreen extends ConsumerStatefulWidget {
  const DriverVerificationScreen({super.key});

  @override
  ConsumerState<DriverVerificationScreen> createState() => _DriverVerificationScreenState();
}

class _DriverVerificationScreenState extends ConsumerState<DriverVerificationScreen> {
  final _form = GlobalKey<FormState>();
  final _licNo = TextEditingController();
  final _licExpiry = TextEditingController();
  final _make = TextEditingController();
  final _model = TextEditingController();
  final _color = TextEditingController();
  final _plate = TextEditingController();
  int _seats = 3;
  PickedImage? _license;
  PickedImage? _regCard;
  PickedImage? _carFront;
  PickedImage? _carSide;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_licNo, _licExpiry, _make, _model, _color, _plate]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final me = ref.read(profileProvider).value;
    if (me == null || !_form.currentState!.validate()) return;
    if (_license == null || _regCard == null || _carFront == null || _carSide == null) {
      showSnack(context, 'Add your licence, registration card and both car photos.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(verificationServiceProvider).submitDriver(
            user: me,
            licenseFront: _license!,
            licenseNumber: _licNo.text,
            licenseExpiry: _licExpiry.text.trim(),
            registrationCard: _regCard!,
            vehiclePhotos: [_carFront!, _carSide!],
            vehicle: VehicleInfo(
              make: _make.text.trim(),
              model: _model.text.trim(),
              color: _color.text.trim(),
              plate: _plate.text.trim().toUpperCase(),
              seats: _seats,
            ),
          );
      HapticFeedback.mediumImpact();
      if (mounted) {
        showSnack(context, 'Driver documents submitted for review.');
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
      appBar: AppBar(title: const Text('Driver verification')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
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
            TextFormField(
              controller: _licExpiry,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(labelText: 'Expiry (DD/MM/YYYY)'),
              validator: (v) =>
                  RegExp(r'^\d{2}/\d{2}/\d{4}$').hasMatch(v?.trim() ?? '') ? null : 'Use DD/MM/YYYY',
            ),
            const SizedBox(height: 24),
            Text('Vehicle', style: context.text.titleMedium),
            const SizedBox(height: 8),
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
                    label: 'Car front (plate visible)',
                    storageLabel: 'car_front',
                    value: _carFront,
                    aspectRatio: 1.2,
                    onChanged: (v) => setState(() => _carFront = v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ImageSlot(
                    label: 'Car side',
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
                    decoration: const InputDecoration(labelText: 'Make', hintText: 'Suzuki'),
                    validator: _required,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _model,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Model', hintText: 'Cultus'),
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
                    decoration: const InputDecoration(labelText: 'Plate', hintText: 'ICT-ABC-123'),
                    validator: (v) => (v?.trim().length ?? 0) < 4 ? 'Enter the plate' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Passenger seats'),
                const Spacer(),
                IconButton(
                  tooltip: 'Fewer seats',
                  onPressed: _seats > 1 ? () => setState(() => _seats--) : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text('$_seats', style: context.text.titleMedium.tabularFigures),
                IconButton(
                  tooltip: 'More seats',
                  onPressed: _seats < 6 ? () => setState(() => _seats++) : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('Submit for review'),
            ),
          ],
        ),
      ),
    );
  }
}
