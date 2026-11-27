import 'package:flutter/material.dart';

import '../l10n.dart';
import '../widgets.dart';

class FulfilmentChoice {
  const FulfilmentChoice({required this.delivery, required this.address});

  const FulfilmentChoice.pickup() : delivery = false, address = 'Kedai Cetak Maju, Parit Raja';

  final bool delivery;
  final String address;
}

/// Screen 6: Delivery and pickup map.
///
/// The map is drawn locally for the prototype. The final build swaps the
/// painter for a Google Maps / OpenStreetMap widget and geocodes the address.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.initial});

  final FulfilmentChoice initial;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late bool _delivery = widget.initial.delivery;
  late final _address = TextEditingController(text: widget.initial.delivery ? widget.initial.address : '');
  bool _locationAllowed = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _askLocation() async {
    final allow = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.location_on),
        title: const Text('Allow TrustFlow to use your location?'),
        content: const Text('Used only to show the distance to the shop and to pin your delivery address.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("Don't allow")),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Allow')),
        ],
      ),
    );
    if (allow ?? false) setState(() => _locationAllowed = true);
  }

  void _confirm() {
    if (_delivery && _address.text.trim().isEmpty) {
      showSnack(context, 'Enter a delivery address first.');
      return;
    }
    Navigator.of(context).pop(
      _delivery ? FulfilmentChoice(delivery: true, address: _address.text.trim()) : const FulfilmentChoice.pickup(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final panel = Card(
      margin: const EdgeInsets.all(12),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.storefront),
                  label: Text(context.tr('Pickup', 'Ambil')),
                ),
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.local_shipping),
                  label: Text(context.tr('Delivery', 'Hantar')),
                ),
              ],
              selected: {_delivery},
              onSelectionChanged: (s) => setState(() => _delivery = s.first),
            ),
            const SizedBox(height: 12),
            if (_delivery)
              TextField(
                controller: _address,
                decoration: const InputDecoration(
                  labelText: 'Delivery address',
                  prefixIcon: Icon(Icons.home),
                  helperText: 'Delivery fee RM 15.00 within Batu Pahat',
                ),
              )
            else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: t.colorScheme.primaryContainer,
                  child: Icon(Icons.location_on, color: t.colorScheme.onPrimaryContainer),
                ),
                title: const Text('Kedai Cetak Maju', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Jalan Perdana 3, Parit Raja${_locationAllowed ? ' · 1.2 km' : ''}'),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                const StatusChip(label: 'Open until 6:00 pm', tone: Tone.success, icon: Icons.schedule),
                if (_locationAllowed)
                  const StatusChip(label: 'Location allowed', tone: Tone.neutral, icon: Icons.my_location)
                else
                  ActionChip(
                    avatar: const Icon(Icons.my_location, size: 18),
                    label: const Text('Use my location'),
                    onPressed: _askLocation,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => showSnack(context, 'Opens directions in your maps app (demo).'),
                    icon: const Icon(Icons.navigation),
                    label: const Text('Directions'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _confirm,
                    icon: const Icon(Icons.check_circle),
                    label: Text(_delivery ? 'Confirm delivery' : 'Confirm pickup'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final map = Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          label: 'Map showing Kedai Cetak Maju in Parit Raja',
          child: CustomPaint(painter: _MapPainter(showUser: _locationAllowed)),
        ),
        Positioned(
          top: 8,
          left: 12,
          right: 12,
          child: SearchBar(
            leading: const BackButton(),
            hintText: 'Search address or shop',
            onSubmitted: (v) => setState(() {
              _delivery = true;
              _address.text = v;
            }),
          ),
        ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth >= 640) {
              return Row(
                children: [
                  Expanded(child: map),
                  SizedBox(width: 380, child: SingleChildScrollView(child: panel)),
                ],
              );
            }
            return Column(
              children: [
                Expanded(child: map),
                panel,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({required this.showUser});

  final bool showUser;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE6EFE0));
    // Blocks
    final block = Paint()..color = const Color(0xFFF1E9DC);
    for (final r in [
      Rect.fromLTWH(w * 0.05, h * 0.08, w * 0.25, h * 0.22),
      Rect.fromLTWH(w * 0.7, h * 0.08, w * 0.25, h * 0.22),
      Rect.fromLTWH(w * 0.05, h * 0.42, w * 0.25, h * 0.25),
    ]) {
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)), block);
    }
    // Park
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.4, h * 0.42, w * 0.25, h * 0.25), const Radius.circular(6)),
      Paint()..color = const Color(0xFFC5DFB8),
    );
    // River
    canvas.drawRect(Rect.fromLTWH(0, h * 0.8, w, h * 0.2), Paint()..color = const Color(0xFFB9D6EE));
    // Roads
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 14;
    canvas.drawLine(Offset(0, h * 0.36), Offset(w, h * 0.36), road);
    canvas.drawLine(Offset(0, h * 0.73), Offset(w, h * 0.73), road);
    canvas.drawLine(Offset(w * 0.35, 0), Offset(w * 0.35, h * 0.8), road);
    canvas.drawLine(Offset(w * 0.67, 0), Offset(w * 0.67, h * 0.8), road);
    // Shop pin
    final shop = Offset(w * 0.5, h * 0.24);
    canvas.drawCircle(shop, 20, Paint()..color = const Color(0xFF1F5AA6));
    final icon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.storefront.codePoint),
        style: TextStyle(fontFamily: Icons.storefront.fontFamily, fontSize: 22, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    icon.paint(canvas, shop - Offset(icon.width / 2, icon.height / 2));
    // User
    if (showUser) {
      final me = Offset(w * 0.18, h * 0.73);
      canvas.drawCircle(me, 14, Paint()..color = const Color(0x331F5AA6));
      canvas.drawCircle(me, 7, Paint()..color = Colors.white);
      canvas.drawCircle(me, 5, Paint()..color = const Color(0xFF1F5AA6));
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.showUser != showUser;
}
