import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../Models/Country_Model.dart';
import '../Models/Customers.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/GlobalChatFab.dart';
import '../utils/PhoneFormatter.dart';

/// Formulario para elegir un cliente al iniciar una nueva orden.
class SelectCustomerForOrderScreen extends StatefulWidget {
  const SelectCustomerForOrderScreen({super.key});

  @override
  State<SelectCustomerForOrderScreen> createState() =>
      _SelectCustomerForOrderScreenState();
}

class _SelectCustomerForOrderScreenState
    extends State<SelectCustomerForOrderScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<Customers> _customers = [];
  List<Country_Model> _countries = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await Future.wait([
        Apis.instance.getCustomersFromDatabase(),
        Apis.instance.getCountries(),
      ]);
      var customers = results[0] as List<Customers>?;
      final countries = results[1] as List<Country_Model>?;

      if (customers == null || customers.isEmpty) {
        customers = await Apis.instance.getCustomers();
      }

      if (!mounted) return;
      setState(() {
        _customers = customers ?? [];
        _countries = countries ?? [];
        _isLoading = false;
        if (_customers.isEmpty) {
          _errorMessage = 'no_customers_found'.tr();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  List<Customers> get _filtered {
    if (_searchQuery.trim().isEmpty) return _customers;
    final q = _searchQuery.trim().toLowerCase();
    return _customers.where((c) {
      final name = c.name?.toLowerCase() ?? '';
      final business = c.businessName?.toLowerCase() ?? '';
      final email = c.email?.toLowerCase() ?? '';
      final phone = (c.phone ?? c.cellPhone ?? '').toLowerCase();
      final tax = c.taxId?.toLowerCase() ?? '';
      return name.contains(q) ||
          business.contains(q) ||
          email.contains(q) ||
          phone.contains(q) ||
          tax.contains(q);
    }).toList();
  }

  String _formatPhone(Customers customer) {
    final raw = customer.phone ?? customer.cellPhone;
    if (raw == null || raw.trim().isEmpty) return '';
    final country = PhoneFormatter.findCountryByName(
      _countries,
      customer.commercialCountry,
    );
    return PhoneFormatter.formatForDisplay(raw, country);
  }

  String _initials(String text) {
    final parts = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      appBar: AppBrandAppBar(
        titleText: 'new_order'.tr(),
        actions: const [
          CompanyChatAppBarButton(),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'select_customer_for_order'.tr(),
                  style: TextStyle(
                    color: Colors.grey[700],
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'search_customers'.tr(),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                    filled: true,
                    fillColor: const Color(0xFFF3F4F6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_isLoading && _customers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                '${list.length} ${'customers'.tr().toLowerCase()}',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          Expanded(child: _buildBody(list)),
        ],
      ),
    );
  }

  Widget _buildBody(List<Customers> list) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null && _customers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.people_outline, size: 56, color: Colors.grey[400]),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[700]),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadData,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: Text('retry'.tr()),
              ),
            ],
          ),
        ),
      );
    }

    if (list.isEmpty) {
      return Center(
        child: Text(
          'no_customers_match_search'.tr(),
          style: TextStyle(color: Colors.grey[600]),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: list.length,
      itemBuilder: (context, index) => _customerTile(list[index]),
    );
  }

  Widget _customerTile(Customers customer) {
    final title = customer.businessDisplayName;
    final subtitle = customer.name;
    final email = customer.email?.trim() ?? '';
    final phone = _formatPhone(customer);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EAED)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).pop(customer),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.12),
                  foregroundColor: AppTheme.primaryColor,
                  child: Text(
                    _initials(title),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      if (subtitle != null &&
                          subtitle.isNotEmpty &&
                          subtitle != customer.businessName) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (email.isNotEmpty || phone.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        if (email.isNotEmpty)
                          Text(
                            email,
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                            ),
                          ),
                        if (phone.isNotEmpty)
                          Text(
                            phone,
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: Colors.grey[400]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
