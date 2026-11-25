import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Models/Country_Model.dart';
import '../Models/Customers.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/PhoneFormatter.dart';

/// Pantalla completa de detalle del cliente (formulario de solo lectura).
class CustomerDetailsScreen extends StatefulWidget {
  final Customers customer;
  final List<Country_Model> countries;

  const CustomerDetailsScreen({
    super.key,
    required this.customer,
    this.countries = const [],
  });

  @override
  State<CustomerDetailsScreen> createState() => _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends State<CustomerDetailsScreen> {
  LatLng? _mapLocation;
  bool _loadingMap = false;
  String? _mapAddress;

  Customers get customer => widget.customer;

  @override
  void initState() {
    super.initState();
    _prepareMap();
  }

  Future<void> _prepareMap() async {
    final queries = _buildGeocodeQueries();
    if (queries.isEmpty) return;

    setState(() {
      _loadingMap = true;
      _mapAddress = queries.first;
    });

    LatLng? location;
    for (final q in queries) {
      location = await _geocodeAddress(q);
      if (location != null) {
        _mapAddress = q;
        break;
      }
    }

    if (!mounted) return;
    setState(() {
      _mapLocation = location;
      _loadingMap = false;
    });
  }

  /// Genera variantes de dirección para geocoding (de más específica a más simple).
  /// Evita duplicar ciudad/estado cuando ya vienen en commercial_address.
  List<String> _buildGeocodeQueries() {
    final seen = <String>{};
    final out = <String>[];

    void add(String? value) {
      final v = value?.trim() ?? '';
      if (v.isEmpty) return;
      final key = v.toLowerCase();
      if (seen.contains(key)) return;
      seen.add(key);
      out.add(v);
    }

    final street = customer.commercialAddress?.trim();
    final city = customer.commercialCity?.trim();
    final state = customer.commercialState?.trim();
    final zip = customer.commercialZipCode?.trim();
    final country = customer.commercialCountry?.trim();
    final zone = customer.commercialZone?.trim();

    // 1) Solo la calle (suele ser la que Nominatim resuelve mejor)
    add(street);

    // 2) Calle + ciudad + estado + zip (sin repetir si ya están en street)
    if (street != null && street.isNotEmpty) {
      final extras = <String>[];
      final streetLower = street.toLowerCase();
      if (city != null &&
          city.isNotEmpty &&
          !streetLower.contains(city.toLowerCase())) {
        extras.add(city);
      }
      if (state != null &&
          state.isNotEmpty &&
          !streetLower.contains(state.toLowerCase()) &&
          (zone == null || !streetLower.contains(zone.toLowerCase()))) {
        extras.add(state);
      }
      if (zip != null &&
          zip.isNotEmpty &&
          !streetLower.contains(zip.toLowerCase())) {
        // Usar solo ZIP5 si viene extendido (60706-3129)
        final zip5 = zip.split('-').first;
        if (!streetLower.contains(zip5.toLowerCase())) {
          extras.add(zip5);
        }
      }
      if (country != null &&
          country.isNotEmpty &&
          !streetLower.contains(country.toLowerCase())) {
        extras.add(country);
      }
      if (extras.isNotEmpty) {
        add('$street, ${extras.join(', ')}');
      }
    }

    // 3) Reconstrucción limpia desde campos estructurados
    final structured = <String>[];
    if (street != null && street.isNotEmpty) {
      // Si street ya trae ciudad/zip, usarla tal cual en structured
      structured.add(street);
    }
    if (city != null && city.isNotEmpty) structured.add(city);
    if (state != null && state.isNotEmpty) {
      structured.add(state);
    } else if (zone != null && zone.isNotEmpty) {
      structured.add(zone);
    }
    if (zip != null && zip.isNotEmpty) structured.add(zip.split('-').first);
    if (country != null && country.isNotEmpty) structured.add(country);
    add(structured.join(', '));

    // 4) Ciudad + estado + país (centro aproximado)
    add([city, state ?? zone, country]
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .join(', '));

    // 5) Fallback: fullCommercialAddress / dispatch
    add(customer.fullCommercialAddress);
    add(customer.fullDispatchAddress);
    add(customer.commercialDeliveryAddress);

    return out;
  }

  Country_Model? get _country {
    return PhoneFormatter.findCountryByName(
      widget.countries,
      customer.commercialCountry,
    );
  }

  String? get _flagPath {
    final sort = _country?.sortname;
    if (sort == null || sort.isEmpty) return null;
    return 'assets/flags/${sort.toLowerCase()}.png';
  }

  String get _formattedPhone =>
      _formatPhone(customer.phone, _country);

  String get _formattedCellPhone =>
      _formatPhone(customer.cellPhone, _country);

  bool _hasText(String? v) => v != null && v.trim().isNotEmpty;

  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String _statusLabel() {
    final s = customer.customerStatus;
    if (s == 1) return 'active'.tr();
    if (s == 0) return 'inactive'.tr();
    if (s == null) return 'unknown'.tr();
    return s.toString();
  }

  bool get _isActive => customer.customerStatus == 1;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      appBar: AppBrandAppBar(
        titleText: 'view_details'.tr(),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildProfileHeader(),
          const SizedBox(height: 20),
          _buildSection(
            title: 'basic_information'.tr(),
            icon: Icons.badge_outlined,
            children: [
              _readOnlyField(
                label: 'contact_name'.tr(),
                value: customer.displayName,
                icon: Icons.person_outline,
              ),
              if (_hasText(customer.businessName))
                _readOnlyField(
                  label: 'business_name'.tr(),
                  value: customer.businessName!,
                  icon: Icons.business_outlined,
                ),
              if (_hasText(customer.taxId))
                _readOnlyField(
                  label: 'text_id'.tr(),
                  value: customer.taxId!,
                  icon: Icons.fingerprint,
                ),
              if (customer.hasDiscount)
                _readOnlyField(
                  label: 'discount'.tr(),
                  value:
                      '${customer.discountPercentage.toStringAsFixed(1)}%',
                  icon: Icons.local_offer_outlined,
                ),
              _readOnlyField(
                label: 'customer_status'.tr(),
                value: _statusLabel(),
                icon: Icons.verified_outlined,
                trailing: _statusChip(),
              ),
            ],
          ),
          _buildSection(
            title: 'contact_information'.tr(),
            icon: Icons.contact_mail_outlined,
            children: [
              if (customer.hasEmail)
                _readOnlyField(
                  label: 'email'.tr(),
                  value: customer.email!,
                  icon: Icons.email_outlined,
                  onTap: () => _launchUri(Uri.parse('mailto:${customer.email}')),
                ),
              if (_formattedPhone.isNotEmpty)
                _readOnlyField(
                  label: 'phone'.tr(),
                  value: _formattedPhone,
                  icon: Icons.phone_outlined,
                  onTap: () => _launchPhone(customer.phone),
                ),
              if (_formattedCellPhone.isNotEmpty)
                _readOnlyField(
                  label: 'cell_phone'.tr(),
                  value: _formattedCellPhone,
                  icon: Icons.smartphone_outlined,
                  onTap: () => _launchPhone(customer.cellPhone),
                ),
            ],
          ),
          if (_hasCommercialBlock)
            _buildSection(
              title: 'commercial_address'.tr(),
              icon: Icons.storefront_outlined,
              children: [
                if (_hasText(customer.commercialAddress))
                  _readOnlyField(
                    label: 'address'.tr(),
                    value: customer.commercialAddress!,
                    icon: Icons.home_outlined,
                  ),
                if (_hasText(customer.commercialDeliveryAddress))
                  _readOnlyField(
                    label: 'delivery_address'.tr(),
                    value: customer.commercialDeliveryAddress!,
                    icon: Icons.local_shipping_outlined,
                  ),
                if (_hasText(customer.commercialZone))
                  _readOnlyField(
                    label: 'zone'.tr(),
                    value: customer.commercialZone!,
                    icon: Icons.map_outlined,
                  ),
                if (_hasText(customer.commercialCity))
                  _readOnlyField(
                    label: 'city'.tr(),
                    value: customer.commercialCity!,
                    icon: Icons.location_city_outlined,
                  ),
                if (_hasText(customer.commercialState))
                  _readOnlyField(
                    label: 'state'.tr(),
                    value: customer.commercialState!,
                    icon: Icons.public_outlined,
                  ),
                if (_hasText(customer.commercialZipCode))
                  _readOnlyField(
                    label: 'zip_code'.tr(),
                    value: customer.commercialZipCode!,
                    icon: Icons.pin_outlined,
                  ),
                if (_hasText(customer.commercialCountry))
                  _readOnlyField(
                    label: 'country'.tr(),
                    value: customer.commercialCountry!,
                    icon: Icons.flag_outlined,
                  ),
              ],
            ),
          if (_hasDispatchBlock)
            _buildSection(
              title: 'dispatch_address'.tr(),
              icon: Icons.local_shipping_outlined,
              children: [
                if (_hasText(customer.dispatchAddress))
                  _readOnlyField(
                    label: 'address'.tr(),
                    value: customer.dispatchAddress!,
                    icon: Icons.home_outlined,
                  ),
                if (_hasText(customer.dispatchDeliveryAddress))
                  _readOnlyField(
                    label: 'delivery_address'.tr(),
                    value: customer.dispatchDeliveryAddress!,
                    icon: Icons.local_shipping_outlined,
                  ),
                if (_hasText(customer.dispatchZone))
                  _readOnlyField(
                    label: 'zone'.tr(),
                    value: customer.dispatchZone!,
                    icon: Icons.map_outlined,
                  ),
                if (_hasText(customer.dispatchCity))
                  _readOnlyField(
                    label: 'city'.tr(),
                    value: customer.dispatchCity!,
                    icon: Icons.location_city_outlined,
                  ),
                if (_hasText(customer.dispatchState))
                  _readOnlyField(
                    label: 'state'.tr(),
                    value: customer.dispatchState!,
                    icon: Icons.public_outlined,
                  ),
                if (_hasText(customer.dispatchZipCode))
                  _readOnlyField(
                    label: 'zip_code'.tr(),
                    value: customer.dispatchZipCode!,
                    icon: Icons.pin_outlined,
                  ),
                if (_hasText(customer.dispatchCountry))
                  _readOnlyField(
                    label: 'country'.tr(),
                    value: customer.dispatchCountry!,
                    icon: Icons.flag_outlined,
                  ),
                if (_hasText(customer.dispatchShippingNotes))
                  _readOnlyField(
                    label: 'shipping_notes'.tr(),
                    value: customer.dispatchShippingNotes!,
                    icon: Icons.notes_outlined,
                    maxLines: 4,
                  ),
              ],
            ),
          if (customer.hasBalance ||
              customer.hasSales ||
              _hasText(customer.notes) ||
              _hasText(customer.custIdKor))
            _buildSection(
              title: 'additional_information'.tr(),
              icon: Icons.info_outline,
              children: [
                if (_hasText(customer.custIdKor))
                  _readOnlyField(
                    label: 'erp_id'.tr(),
                    value: customer.custIdKor!,
                    icon: Icons.qr_code_2_outlined,
                  ),
                if (customer.hasBalance)
                  _readOnlyField(
                    label: 'balance_id'.tr(),
                    value:
                        '\$${customer.balanceAsDouble.toStringAsFixed(2)}',
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                if (customer.hasSales)
                  _readOnlyField(
                    label: 'sales'.tr(),
                    value: '\$${customer.salesAsDouble.toStringAsFixed(2)}',
                    icon: Icons.trending_up,
                  ),
                if (_hasText(customer.notes))
                  _readOnlyField(
                    label: 'notes'.tr(),
                    value: customer.notes!,
                    icon: Icons.sticky_note_2_outlined,
                    maxLines: 5,
                  ),
              ],
            ),
          if (_mapAddress != null) _buildMapSection(),
        ],
      ),
    );
  }

  bool get _hasCommercialBlock =>
      _hasText(customer.commercialAddress) ||
      _hasText(customer.commercialDeliveryAddress) ||
      _hasText(customer.commercialZone) ||
      _hasText(customer.commercialCity) ||
      _hasText(customer.commercialState) ||
      _hasText(customer.commercialZipCode) ||
      _hasText(customer.commercialCountry);

  bool get _hasDispatchBlock =>
      _hasText(customer.dispatchAddress) ||
      _hasText(customer.dispatchDeliveryAddress) ||
      _hasText(customer.dispatchZone) ||
      _hasText(customer.dispatchCity) ||
      _hasText(customer.dispatchState) ||
      _hasText(customer.dispatchZipCode) ||
      _hasText(customer.dispatchCountry) ||
      _hasText(customer.dispatchShippingNotes);

  Widget _buildProfileHeader() {
    final flag = _flagPath;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryColor.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                child: Text(
                  _initials(customer.displayName),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (flag != null)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 24,
                    height: 18,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      flag,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customer.displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                ),
                if (_hasText(customer.businessName) &&
                    customer.businessName!.trim().toLowerCase() !=
                        customer.displayName.trim().toLowerCase()) ...[
                  const SizedBox(height: 4),
                  Text(
                    customer.businessName!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 13,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (customer.customerId != null)
                      _headerPill('ID ${customer.customerId}'),
                    _headerPill(_statusLabel()),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _statusChip() {
    final color = _isActive ? AppTheme.successColor : Colors.grey.shade600;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        _statusLabel(),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final fields = children
        .where((c) => !(c is SizedBox && c.child == null && c.height == null))
        .toList();
    if (fields.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 20, color: AppTheme.primaryColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.secondaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: Colors.grey.shade200),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(children: fields),
          ),
        ],
      ),
    );
  }

  Widget _readOnlyField({
    required String label,
    required String value,
    required IconData icon,
    VoidCallback? onTap,
    Widget? trailing,
    int maxLines = 2,
  }) {
    if (!_hasText(value)) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            filled: true,
            fillColor: const Color(0xFFFAFAFA),
            prefixIcon: Icon(icon, color: AppTheme.primaryColor),
            suffixIcon: trailing != null
                ? Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: trailing,
                  )
                : (onTap != null
                    ? Icon(Icons.open_in_new,
                        size: 18, color: Colors.grey.shade500)
                    : null),
            suffixIconConstraints: trailing != null
                ? const BoxConstraints(minWidth: 0, minHeight: 0)
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.primaryColor),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
          child: Text(
            value,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppTheme.secondaryColor,
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMapSection() {
    return _buildSection(
      title: 'location_on_map'.tr(),
      icon: Icons.map_outlined,
      children: [
        Container(
          height: 240,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          clipBehavior: Clip.antiAlias,
          child: _loadingMap
              ? const Center(child: CircularProgressIndicator())
              : (_mapLocation != null
                  ? FlutterMap(
                      options: MapOptions(
                        initialCenter: _mapLocation!,
                        initialZoom: 15,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.fullvendorsalesmanv2',
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _mapLocation!,
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.location_on,
                                color: AppTheme.primaryColor,
                                size: 40,
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.location_off,
                                size: 40, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            Text(
                              'could_not_get_location'.tr(),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: _loadingMap ? null : _prepareMap,
                              icon: const Icon(Icons.refresh, size: 18),
                              label: Text('retry'.tr()),
                            ),
                          ],
                        ),
                      ),
                    )),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              if (_mapLocation != null) {
                _openMapsAt(_mapLocation!.latitude, _mapLocation!.longitude);
              } else if (_mapAddress != null) {
                _openMapsAddress(_mapAddress!);
              }
            },
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text('open_in_google_maps'.tr()),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.primaryColor,
              side: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  // --- Teléfonos / acciones ---

  String _formatPhone(String? phone, Country_Model? country) {
    return PhoneFormatter.formatForDisplay(phone, country);
  }

  Future<void> _launchPhone(String? phone) async {
    final digits = PhoneFormatter.digitsForDialing(phone, _country);
    if (digits.isEmpty) return;
    await _launchUri(Uri.parse('tel:+$digits'));
  }

  Future<void> _launchUri(Uri uri) async {
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (_) {}
  }

  Future<void> _openMapsAt(double lat, double lng) async {
    await _launchUri(Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    ));
  }

  Future<void> _openMapsAddress(String address) async {
    final q = Uri.encodeComponent(address);
    await _launchUri(Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$q',
    ));
  }

  Future<LatLng?> _geocodeAddress(String address) async {
    final loc = await _geocodeNominatim(address);
    if (loc != null) return loc;
    final photon = await _geocodePhoton(address);
    if (photon != null) return photon;
    return _geocodeOpenMeteo(address);
  }

  Future<LatLng?> _geocodeNominatim(String address) async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?q=${Uri.encodeComponent(address)}'
        '&format=json&limit=1&addressdetails=0',
      );
      final response = await http.get(
        url,
        headers: {
          // Nominatim exige User-Agent identificable
          'User-Agent': 'FullVendorSalesman/1.0.3 (mobile; contact@fullvendor.com)',
          'Accept': 'application/json',
          'Accept-Language': 'en',
        },
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final data = json.decode(response.body);
      if (data is! List || data.isEmpty) return null;
      final lat = double.tryParse(data[0]['lat']?.toString() ?? '');
      final lon = double.tryParse(data[0]['lon']?.toString() ?? '');
      if (lat == null || lon == null) return null;
      return LatLng(lat, lon);
    } catch (_) {
      return null;
    }
  }

  Future<LatLng?> _geocodePhoton(String address) async {
    try {
      final url = Uri.parse(
        'https://photon.komoot.io/api/?q=${Uri.encodeComponent(address)}&limit=1',
      );
      final response = await http
          .get(
            url,
            headers: {
              'User-Agent': 'FullVendorSalesman/1.0.3',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final data = json.decode(response.body);
      final features = data is Map ? data['features'] : null;
      if (features is! List || features.isEmpty) return null;
      final coords = features[0]['geometry']?['coordinates'];
      if (coords is! List || coords.length < 2) return null;
      final lon = (coords[0] as num?)?.toDouble();
      final lat = (coords[1] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      return LatLng(lat, lon);
    } catch (_) {
      return null;
    }
  }

  Future<LatLng?> _geocodeOpenMeteo(String address) async {
    try {
      final url = Uri.parse(
        'https://geocoding-api.open-meteo.com/v1/search'
        '?name=${Uri.encodeComponent(address)}&count=1&language=en&format=json',
      );
      final response = await http
          .get(url)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final data = json.decode(response.body);
      final results = data is Map ? data['results'] : null;
      if (results is! List || results.isEmpty) return null;
      final lat = (results[0]['latitude'] as num?)?.toDouble();
      final lon = (results[0]['longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      return LatLng(lat, lon);
    } catch (_) {
      return null;
    }
  }
}
