import '../Models/User.dart';
import '../Models/AppAccess.dart';
import '../Models/Company.dart';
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
  User? profile;
  AppAccess? Acceso;
  List<Company>? Companies;
  Database? userDatabase;

  // Variables temporales para cliente seleccionado al entrar a productos
  int? tempCustomerId;
  int? tempCustomerGroupId;
  double? tempCustomerDiscount;
}
