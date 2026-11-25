import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';

import '../application/globalVariables.dart';
import '../db/shared_pref.dart';
import '../utils/platform_info.dart';
import 'apis.dart';

class MobileSyncDecision {
  final String syncMode;
  final bool isTotal;
  final bool isPartial;
  final bool neverSynced;
  final int? changesCount;
  final int threshold;
  final int syncLogId;
  final Map<String, int> groups;

  const MobileSyncDecision({
    required this.syncMode,
    required this.isTotal,
    required this.isPartial,
    required this.neverSynced,
    required this.changesCount,
    required this.threshold,
    required this.syncLogId,
    required this.groups,
  });

  factory MobileSyncDecision.fromJson(Map<String, dynamic> json) {
    final groupsRaw = json['groups'];
    final groups = <String, int>{
      'products': 0,
      'customers': 0,
      'categories': 0,
      'orders': 0,
    };
    if (groupsRaw is Map) {
      for (final e in groupsRaw.entries) {
        groups[e.key.toString()] =
            int.tryParse('${e.value}') ?? 0;
      }
    }
    final mode = '${json['sync_mode'] ?? 'total'}';
    final isTotal = json['is_total'] == true || mode == 'total';
    return MobileSyncDecision(
      syncMode: mode,
      isTotal: isTotal,
      isPartial: json['is_partial'] == true || !isTotal,
      neverSynced: json['never_synced'] == true,
      changesCount: json['changes_count'] == null
          ? null
          : int.tryParse('${json['changes_count']}'),
      threshold: int.tryParse('${json['threshold']}') ?? 500,
      syncLogId: int.tryParse('${json['sync_log_id']}') ?? 0,
      groups: groups,
    );
  }
}

class MobileSyncDeltaItem {
  final int entityId;
  final String action;
  final Map<String, dynamic>? data;

  const MobileSyncDeltaItem({
    required this.entityId,
    required this.action,
    this.data,
  });

  bool get isDeleted => action == 'deleted';

  factory MobileSyncDeltaItem.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? data;
    final raw = json['data'];
    if (raw is Map) {
      data = Map<String, dynamic>.from(raw);
    }
    return MobileSyncDeltaItem(
      entityId: int.tryParse('${json['entity_id']}') ?? 0,
      action: '${json['action'] ?? ''}',
      data: data,
    );
  }
}

/// Cliente de `/api/v3/movilregister` y `/api/v3/movilsync*`.
class MobileSyncApi {
  MobileSyncApi._();
  static final MobileSyncApi instance = MobileSyncApi._();

  Dio get _dio => Apis.instance.dio;

  Options _authOptions() {
    final token = fullvendorsalesmanSharedPref.instance.token;
    return Options(
      headers: {
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      responseType: ResponseType.json,
      validateStatus: (s) => s != null && s < 500,
    );
  }

  int _companyId() {
    final globals = GlobalVariables();
    if (globals.companyId > 0) return globals.companyId;
    return fullvendorsalesmanSharedPref.instance.companyId ?? 0;
  }

  /// UUID estable del dispositivo (persistido en prefs).
  Future<String> ensureDeviceUuid() async {
    final prefs = fullvendorsalesmanSharedPref.instance;
    var id = prefs.deviceUuid;
    if (id.isEmpty) {
      id = const Uuid().v4();
      prefs.deviceUuid = id;
    }
    return id;
  }

  Future<Map<String, dynamic>> _deviceMeta() async {
    String deviceName = 'FullVendor Salesman';
    String deviceType = 'unknown';
    String osVersion = '';
    String model = '';
    String manufacturer = '';

    try {
      final info = DeviceInfoPlugin();
      if (kIsWeb) {
        final w = await info.webBrowserInfo;
        deviceType = 'web';
        deviceName = w.browserName.name;
        model = w.platform ?? '';
        manufacturer = w.vendor ?? '';
        // API limita os_version a 64 chars; appVersion de Chrome es el UA completo.
        final raw = (w.appVersion ?? w.userAgent ?? 'web').trim();
        osVersion = raw.length > 64 ? raw.substring(0, 64) : raw;
      } else if (isAndroidPlatform) {
        final a = await info.androidInfo;
        deviceType = 'android';
        deviceName = a.model;
        model = a.model;
        manufacturer = a.manufacturer;
        osVersion = 'Android ${a.version.release}';
      } else if (isIOSPlatform) {
        final i = await info.iosInfo;
        deviceType = 'ios';
        deviceName = i.name;
        model = i.utsname.machine;
        manufacturer = 'Apple';
        osVersion = '${i.systemName} ${i.systemVersion}';
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        deviceType = 'windows';
        final w = await info.windowsInfo;
        deviceName = w.computerName;
        osVersion = w.displayVersion;
      }
    } catch (e) {
      print('⚠️ MobileSync device info: $e');
    }

    String appVersion = versionName;
    try {
      final pkg = await PackageInfo.fromPlatform();
      appVersion = pkg.version;
    } catch (_) {}

    if (osVersion.length > 64) {
      osVersion = osVersion.substring(0, 64);
    }

    return {
      'device_name': deviceName,
      'device_type': deviceType,
      'os_version': osVersion,
      'app_version': appVersion,
      'model': model,
      'manufacturer': manufacturer,
    };
  }

  Map<String, dynamic>? _unwrapData(dynamic body) {
    if (body is! Map) return null;
    final map = Map<String, dynamic>.from(body);
    final data = map['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return map;
  }

  /// POST /api/v3/movilregister
  Future<bool> registerDevice() async {
    final uuid = await ensureDeviceUuid();
    final companyId = _companyId();
    final meta = await _deviceMeta();
    final url = '${baseUrlV3}movilregister';
    print('📱 MobileSync register → $url uuid=$uuid company=$companyId');

    final response = await _dio.post(
      url,
      data: {
        'device_uuid': uuid,
        if (companyId > 0) 'company_id': companyId,
        ...meta,
      },
      options: _authOptions(),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      print('✅ MobileSync device registered/updated');
      return true;
    }
    print(
        '❌ MobileSync register HTTP ${response.statusCode}: ${response.data}');
    return false;
  }

  /// POST /api/v3/movilsync → total | partial
  Future<MobileSyncDecision> evaluateSync() async {
    final uuid = await ensureDeviceUuid();
    final companyId = _companyId();
    final url = '${baseUrlV3}movilsync';
    print('🔄 MobileSync evaluate → $url');

    final response = await _dio.post(
      url,
      data: {
        'device_uuid': uuid,
        if (companyId > 0) 'company_id': companyId,
      },
      options: _authOptions(),
    );

    if (response.statusCode != 200) {
      throw DioException(
        requestOptions: response.requestOptions,
        response: response,
        message: 'movilsync HTTP ${response.statusCode}',
      );
    }

    final data = _unwrapData(response.data);
    if (data == null) {
      throw StateError('movilsync: respuesta sin data');
    }
    final decision = MobileSyncDecision.fromJson(data);
    print(
        '📊 MobileSync mode=${decision.syncMode} changes=${decision.changesCount} groups=${decision.groups}');
    return decision;
  }

  /// GET/POST /api/v3/movilsync/{group}
  Future<List<MobileSyncDeltaItem>> pullDeltas(String group) async {
    final uuid = await ensureDeviceUuid();
    final companyId = _companyId();
    final url = '${baseUrlV3}movilsync/$group';
    print('📥 MobileSync deltas $group → $url');

    final response = await _dio.get(
      url,
      queryParameters: {
        'device_uuid': uuid,
        if (companyId > 0) 'company_id': companyId,
      },
      options: _authOptions(),
    );

    if (response.statusCode == 422) {
      throw StateError('requires_total_sync');
    }
    if (response.statusCode != 200) {
      throw DioException(
        requestOptions: response.requestOptions,
        response: response,
        message: 'movilsync/$group HTTP ${response.statusCode}',
      );
    }

    final data = _unwrapData(response.data);
    final itemsRaw = data?['items'];
    if (itemsRaw is! List) return [];
    return itemsRaw
        .whereType<Map>()
        .map((e) => MobileSyncDeltaItem.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.entityId > 0)
        .toList();
  }

  /// POST /api/v3/movilsync/complete
  Future<bool> completeSync({required int syncLogId}) async {
    final uuid = await ensureDeviceUuid();
    final url = '${baseUrlV3}movilsync/complete';
    print('✅ MobileSync complete → $url log=$syncLogId');

    final response = await _dio.post(
      url,
      data: {
        'device_uuid': uuid,
        if (syncLogId > 0) 'sync_log_id': syncLogId,
      },
      options: _authOptions(),
    );

    if (response.statusCode == 200) {
      print('✅ MobileSync marked complete');
      return true;
    }
    print(
        '❌ MobileSync complete HTTP ${response.statusCode}: ${response.data}');
    return false;
  }
}
