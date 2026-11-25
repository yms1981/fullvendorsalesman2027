import 'package:flutter/foundation.dart';
import '../Models/User.dart';
import '../Models/AppAccess.dart';
import '../Models/Company.dart';
import '../Models/CompanyFormats_Model.dart';
import 'package:sqflite/sqflite.dart';

class GlobalVariables {
  // Crear una instancia única (singleton)
  static final GlobalVariables _instance = GlobalVariables._internal();

  // Constructor privado
  GlobalVariables._internal();

  // Método factory para obtener la misma instancia
  factory GlobalVariables() {
    return _instance;
  }

  // Servicio de base de datos

  // Variables globales
  int companyId = 0;
  int customerId = 0;
  int salesCount = 0;
  int customersCount = 0;
  int categoriesCount = 0;
  int ordersCount = 0;
  int productsCount = 0;
  int invoicesCount = 0;
  int paymentsCount = 0;
  int quotesCount = 0;
  int returnsCount = 0;
  double totalSales = 0;

  /// Incrementar tras actualizar conteos → DashboardTab se redibuja.
  final ValueNotifier<int> statsRevision = ValueNotifier<int>(0);

  void notifyStatsChanged() {
    statsRevision.value++;
  }
  User? profile;
  AppAccess? Acceso;
  List<Company>? Companies;
  CompanyFormats? companyFormats;
  Database? userDatabase;

  // Variables temporales para cliente seleccionado al entrar a productos
  int? tempCustomerId;
  int? tempCustomerGroupId;
  double? tempCustomerDiscount;
  String tempCustomerName = '';

  /// Nombre del cliente de la orden (AppBar en Products).
  final ValueNotifier<String> orderCustomerName = ValueNotifier<String>('');

  /// Cambia cuando el cliente de la orden se actualiza (para refrescar Products).
  final ValueNotifier<int?> orderCustomerIdNotifier = ValueNotifier<int?>(null);

  void setOrderCustomer({
    int? customerId,
    int? groupId,
    double? discount,
    String? name,
  }) {
    tempCustomerId = customerId;
    tempCustomerGroupId = groupId;
    tempCustomerDiscount = discount;
    final n = (name ?? '').trim();
    tempCustomerName = n;
    orderCustomerName.value = n;
    if (orderCustomerIdNotifier.value != customerId) {
      orderCustomerIdNotifier.value = customerId;
    }
  }

  /// Quita el cliente de la orden (Home / Products / Cart).
  void clearOrderCustomer() {
    setOrderCustomer(
      customerId: null,
      groupId: null,
      discount: null,
      name: '',
    );
  }

  /// Categoría pendiente al navegar desde CategoriesTab → ProductsTab
  int? pendingCategoryFilterId;
}
