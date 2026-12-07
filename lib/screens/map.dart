import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/repository.dart';
import '../l10n.dart';
import '../location.dart';
import '../widgets.dart';

class FulfilmentChoice {
  const FulfilmentChoice({required this.delivery, required this.address});

  const FulfilmentChoice.pickup() : delivery = false, address = 'Kedai Cetak Maju, Parit Raja';

  final bool delivery;
  final String address;
}

/// Widget tests have no network, so map tiles are left out there.
final bool _loadTiles = !Platform.environment.containsKey('FLUTTER_TEST');

/// Screen 6: delivery and pickup map (OpenStreetMap).
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.initial});

  final FulfilmentChoice initial;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late bool _delivery = widget.initial.delivery;
  late final _address = TextEditingController(text: widget.initial.delivery ? widget.initial.address : '');
  final _map = MapController();
  LatLng? _me;
  LatLng? _pin;
  bool _busy = false;

  @override
  void dispose() {
    _address.dispose();
    _map.dispose();
    super.dispose();
  }

  /// Runs a lookup with a progress bar, showing why it failed if it does.
  Future<void> _lookUp(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not reach the map service. Check your connection.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Says why first, then lets the phone ask for permission.
  Future<void> _useMyLocation() async {
    final allow = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.location_on),
        title: const Text('Use your location?'),
        content: const Text(
          'Used to show the distance to the shop and to fill in your delivery address. '
          'The position is sent to OpenStreetMap to find the address.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continue')),
        ],
      ),
    );
    if (!(allow ?? false) || !mounted) return;
    await _lookUp(() async {
      final me = await locationService.current();
      if (!mounted) return;
      setState(() => _me = me);
      _map.move(me, 15);
      if (!_delivery) return;
      final address = await locationService.addressAt(me);
      if (!mounted || address == null) return;
      setState(() {
        _pin = me;
        _address.text = address;
      });
    });
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) return;
    await _lookUp(() async {
      final place = await locationService.search(query.trim());
      if (!mounted) return;
      if (place == null) {
        showSnack(context, 'No place found. Try the street and town.');
        return;
      }
      setState(() {
        _delivery = true;
        _pin = place.point;
        _address.text = place.address;
      });
      _map.move(place.point, 16);
    });
  }

  Future<void> _directions() async {
    final url = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${kShopPoint.latitude},${kShopPoint.longitude}',
    });
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Some phones throw instead of returning false.
    }
    if (!opened && mounted) showSnack(context, 'No app could open directions.');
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

  String? get _distance {
    final from = _delivery ? _pin : _me;
    return from == null ? null : '${kmBetween(from, kShopPoint).toStringAsFixed(1)} km from the shop';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final distance = _distance;
    final panel = Card(
      margin: const EdgeInsets.all(12),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PillTabs<bool>(
              tabs: [
                PillTab(false, context.tr('Pickup', 'Ambil'), icon: Icons.storefront),
                PillTab(true, context.tr('Delivery', 'Hantar'), icon: Icons.local_shipping),
              ],
              selected: _delivery,
              onChanged: (v) => setState(() => _delivery = v),
            ),
            const SizedBox(height: 12),
            if (_delivery)
              TextField(
                controller: _address,
                minLines: 1,
                maxLines: 3,
                keyboardType: TextInputType.streetAddress,
                textInputAction: TextInputAction.search,
                onSubmitted: _search,
                decoration: InputDecoration(
                  labelText: 'Delivery address',
                  prefixIcon: const Icon(Icons.home),
                  suffixIcon: IconButton(
                    tooltip: 'Find on map',
                    icon: const Icon(Icons.search),
                    onPressed: _busy ? null : () => _search(_address.text),
                  ),
                  helperText: 'Delivery fee RM 15.00 within Batu Pahat',
                  helperMaxLines: 2,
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
                subtitle: const Text('Jalan Perdana 3, Parit Raja'),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                const StatusChip(label: 'Open until 6:00 pm', tone: Tone.success, icon: Icons.schedule),
                if (distance != null) StatusChip(label: distance, tone: Tone.neutral, icon: Icons.straighten),
                ActionChip(
                  avatar: const Icon(Icons.my_location, size: 18),
                  label: const Text('Use my location'),
                  onPressed: _busy ? null : _useMyLocation,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _directions,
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

    Marker marker(LatLng point, IconData icon, Color color, String label) => Marker(
      point: point,
      width: 44,
      height: 44,
      child: Semantics(
        label: label,
        child: CircleAvatar(
          backgroundColor: color,
          child: Icon(icon, color: t.colorScheme.onPrimary),
        ),
      ),
    );

    final map = Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          label: 'Map showing Kedai Cetak Maju in Parit Raja',
          child: FlutterMap(
            mapController: _map,
            options: const MapOptions(initialCenter: kShopPoint, initialZoom: 15),
            children: [
              if (_loadTiles)
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.trustflow.trustflow',
                ),
              MarkerLayer(
                markers: [
                  marker(kShopPoint, Icons.storefront, t.colorScheme.primary, 'The shop'),
                  if (_delivery && _pin != null)
                    marker(_pin!, Icons.home, t.colorScheme.tertiary, 'Delivery address'),
                  if (_me != null) marker(_me!, Icons.person, t.colorScheme.tertiary, 'You are here'),
                ],
              ),
              // Required by OpenStreetMap's licence. Plain text, so it wraps on
              // narrow screens and with large text.
              Align(
                alignment: Alignment.bottomRight,
                child: ColoredBox(
                  color: t.colorScheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text('© OpenStreetMap contributors', style: t.textTheme.bodySmall),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 8,
          left: 12,
          right: 12,
          child: SearchBar(
            leading: const BackButton(),
            hintText: 'Search address',
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
          ),
        ),
        if (_busy)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LinearProgressIndicator(semanticsLabel: 'Looking up the location'),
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
            // On a small phone with large text the panel scrolls, so the map
            // keeps at least part of the screen.
            return Column(
              children: [
                Expanded(child: map),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: c.maxHeight * 0.65),
                  child: SingleChildScrollView(child: panel),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
