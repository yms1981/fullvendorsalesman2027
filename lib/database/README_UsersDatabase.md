# Base de Datos de Usuarios Logueados

## Descripción

Esta base de datos independiente almacena información de todos los usuarios que se han logueado en la aplicación, permitiendo recordarlos y gestionar sus sesiones.

## Estructura de la Base de Datos

### Tabla: `logged_users`
Almacena información básica de los usuarios logueados.

| Campo | Tipo | Descripción |
|-------|------|-------------|
| `id` | INTEGER | Clave primaria |
| `user_id` | INTEGER | ID único del usuario |
| `user_name` | TEXT | Nombre del usuario |
| `user_email` | TEXT | Email del usuario |
| `user_token` | TEXT | Token de autenticación |
| `company_id` | INTEGER | ID de la compañía |
| `company_name` | TEXT | Nombre de la compañía |
| `language_id` | INTEGER | ID del idioma preferido |
| `last_login_date` | TEXT | Fecha del último login |
| `login_count` | INTEGER | Número de logins realizados |
| `is_active` | INTEGER | Si el usuario está activo (1/0) |
| `created_at` | TEXT | Fecha de creación |
| `updated_at` | TEXT | Fecha de actualización |

### Tabla: `login_history`
Registra el historial de todos los logins.

| Campo | Tipo | Descripción |
|-------|------|-------------|
| `id` | INTEGER | Clave primaria |
| `user_id` | INTEGER | ID del usuario |
| `login_date` | TEXT | Fecha del login |
| `login_ip` | TEXT | IP desde la cual se logueó |
| `device_info` | TEXT | Información del dispositivo |
| `success` | INTEGER | Si el login fue exitoso (1/0) |
| `failure_reason` | TEXT | Razón del fallo (si aplica) |
| `created_at` | TEXT | Fecha de creación |

### Tabla: `active_sessions`
Maneja las sesiones activas de los usuarios.

| Campo | Tipo | Descripción |
|-------|------|-------------|
| `id` | INTEGER | Clave primaria |
| `user_id` | INTEGER | ID del usuario |
| `session_token` | TEXT | Token único de la sesión |
| `login_date` | TEXT | Fecha del login |
| `last_activity` | TEXT | Fecha de la última actividad |
| `device_info` | TEXT | Información del dispositivo |
| `is_active` | INTEGER | Si la sesión está activa (1/0) |
| `created_at` | TEXT | Fecha de creación |

### Tabla: `user_settings`
Almacena configuraciones personalizadas de cada usuario.

| Campo | Tipo | Descripción |
|-------|------|-------------|
| `id` | INTEGER | Clave primaria |
| `user_id` | INTEGER | ID del usuario |
| `remember_login` | INTEGER | Si recordar login (1/0) |
| `auto_login` | INTEGER | Si auto-login está habilitado (1/0) |
| `language_preference` | TEXT | Idioma preferido |
| `theme_preference` | TEXT | Tema preferido |
| `notifications_enabled` | INTEGER | Si las notificaciones están habilitadas (1/0) |
| `created_at` | TEXT | Fecha de creación |
| `updated_at` | TEXT | Fecha de actualización |

## Clases Principales

### `UsersDatabase`
Maneja la creación y configuración de la base de datos.

```dart
// Obtener la instancia de la base de datos
final db = await UsersDatabase.database;

// Obtener información de la base de datos
final info = await UsersDatabase.getDatabaseInfo();

// Cerrar la base de datos
await UsersDatabase.closeDatabase();
```

### `UsersDatabaseHelper`
Proporciona métodos para operaciones CRUD.

```dart
// Guardar un usuario logueado
await UsersDatabaseHelper.saveLoggedUser(userData);

// Obtener todos los usuarios
final users = await UsersDatabaseHelper.getAllLoggedUsers();

// Obtener usuarios activos
final activeUsers = await UsersDatabaseHelper.getActiveUsers();

// Registrar un login
await UsersDatabaseHelper.logLogin(userId, loginIp: '192.168.1.1');

// Crear sesión activa
await UsersDatabaseHelper.createActiveSession(userId, sessionToken);

// Obtener estadísticas
final stats = await UsersDatabaseHelper.getUserStats();
```

### `UsersDataConverter`
Convierte datos entre modelos y formato de base de datos.

```dart
// Convertir LoginDataModel a formato de base de datos
final userMap = UsersDataConverter.toLoggedUserMap(loginData);

// Generar token de sesión
final sessionToken = UsersDataConverter.generateSessionToken();

// Obtener información del dispositivo
final deviceInfo = UsersDataConverter.getDeviceInfo();

// Validar acceso salesman
final hasAccess = UsersDataConverter.hasSalesmanAccess(loginData);
```

## Funcionalidades Principales

### 1. Gestión de Usuarios
- ✅ Guardar usuarios logueados
- ✅ Actualizar información de usuarios
- ✅ Obtener lista de usuarios
- ✅ Filtrar usuarios activos
- ✅ Desactivar usuarios

### 2. Historial de Logins
- ✅ Registrar cada login
- ✅ Almacenar IP y dispositivo
- ✅ Registrar logins fallidos
- ✅ Obtener historial por usuario
- ✅ Obtener historial completo

### 3. Gestión de Sesiones
- ✅ Crear sesiones activas
- ✅ Actualizar última actividad
- ✅ Cerrar sesiones
- ✅ Obtener sesiones activas
- ✅ Cerrar todas las sesiones de un usuario

### 4. Configuraciones de Usuario
- ✅ Guardar preferencias
- ✅ Obtener configuraciones
- ✅ Actualizar configuraciones
- ✅ Recordar login
- ✅ Auto-login

### 5. Estadísticas y Reportes
- ✅ Total de usuarios
- ✅ Usuarios activos
- ✅ Total de logins
- ✅ Logins exitosos
- ✅ Sesiones activas

## Integración con LoginScreen

La base de datos se integra automáticamente en el proceso de login:

```dart
// En LoginScreen._handleLogin()
if (loginData != null && loginData.user?.token != null) {
  // 1. Guardar usuario en base de datos de usuarios
  final loggedUserMap = UsersDataConverter.toLoggedUserMap(loginData);
  await UsersDatabaseHelper.saveLoggedUser(loggedUserMap);

  // 2. Registrar login en historial
  await UsersDatabaseHelper.logLogin(
    loginData.user!.id!,
    loginIp: UsersDataConverter.getLoginIp(),
    deviceInfo: UsersDataConverter.getDeviceInfo(),
    success: true,
  );

  // 3. Crear sesión activa
  final sessionToken = UsersDataConverter.generateSessionToken();
  await UsersDatabaseHelper.createActiveSession(
    loginData.user!.id!,
    sessionToken,
    deviceInfo: UsersDataConverter.getDeviceInfo(),
  );

  // 4. Guardar configuraciones
  final userSettingsMap = UsersDataConverter.toUserSettingsMap(loginData);
  await UsersDatabaseHelper.saveUserSettings(
    loginData.user!.id!,
    userSettingsMap,
  );
}
```

## Casos de Uso

### 1. Recordar Usuarios
```dart
// Obtener usuarios que han hecho login antes
final loggedUsers = await UsersDatabaseHelper.getAllLoggedUsers();

// Mostrar lista de usuarios para selección rápida
for (final user in loggedUsers) {
  print('${user['user_name']} - ${user['user_email']}');
}
```

### 2. Historial de Actividad
```dart
// Obtener historial de un usuario específico
final history = await UsersDatabaseHelper.getLoginHistory(userId);

// Mostrar actividad reciente
for (final login in history.take(10)) {
  print('${login['login_date']} - ${login['device_info']}');
}
```

### 3. Gestión de Sesiones
```dart
// Obtener sesiones activas
final sessions = await UsersDatabaseHelper.getActiveSessions();

// Cerrar sesiones inactivas
for (final session in sessions) {
  final lastActivity = DateTime.parse(session['last_activity']);
  if (DateTime.now().difference(lastActivity).inHours > 24) {
    await UsersDatabaseHelper.closeSession(session['session_token']);
  }
}
```

### 4. Estadísticas de Uso
```dart
// Obtener estadísticas generales
final stats = await UsersDatabaseHelper.getUserStats();

print('Total usuarios: ${stats['total_users']}');
print('Usuarios activos: ${stats['active_users']}');
print('Total logins: ${stats['total_logins']}');
```

## Limpieza de Datos

La base de datos incluye funcionalidad para limpiar datos antiguos:

```dart
// Limpiar usuarios inactivos por más de 30 días
final cleaned = await UsersDatabaseHelper.cleanOldData();
print('Usuarios inactivos marcados: $cleaned');
```

## Ventajas

1. **Persistencia**: Los usuarios se recuerdan entre sesiones
2. **Historial**: Seguimiento completo de actividad
3. **Seguridad**: Gestión de sesiones y tokens
4. **Personalización**: Configuraciones por usuario
5. **Estadísticas**: Métricas de uso de la aplicación
6. **Limpieza**: Gestión automática de datos antiguos

## Consideraciones de Seguridad

- Los tokens se almacenan de forma segura
- Las sesiones tienen expiración automática
- Se registra información de dispositivo e IP
- Los datos antiguos se limpian automáticamente
- Las configuraciones son privadas por usuario

Esta base de datos proporciona una base sólida para funcionalidades avanzadas como "Recordar usuario", "Historial de actividad", "Gestión de sesiones" y "Estadísticas de uso".
