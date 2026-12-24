import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'export_file.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class ApiUser {
  const ApiUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.mustChangePassword,
    required this.canExport,
  });

  final int id;
  final String username;
  final String displayName;
  final String role;
  final bool mustChangePassword;
  final bool canExport;

  factory ApiUser.fromJson(Map<String, dynamic> json) => ApiUser(
        id: (json['id'] as num).toInt(),
        username: json['username'] as String,
        displayName: json['display_name'] as String,
        role: json['role'] as String,
        mustChangePassword: json['must_change_password'] as bool? ?? false,
        canExport: json['can_export'] as bool? ?? false,
      );
}

class BranchOption {
  const BranchOption({
    required this.id,
    required this.code,
    required this.name,
  });

  final int id;
  final String code;
  final String name;

  factory BranchOption.fromJson(Map<String, dynamic> json) => BranchOption(
        id: (json['id'] as num).toInt(),
        code: json['code'] as String,
        name: json['name'] as String,
      );
}

class CampaignOption {
  CampaignOption.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        name = json['name'] as String,
        sortOrder = (json['sort_order'] as num).toInt(),
        isActive = json['is_active'] as bool;

  final int id, sortOrder;
  final String name;
  final bool isActive;
}

class BookingOptions {
  BookingOptions.fromJson(Map<String, dynamic> json)
      : requireCallDirection = json['require_call_direction'] as bool,
        requireCampaign = json['require_campaign'] as bool,
        campaigns = (json['campaigns'] as List)
            .map((item) => CampaignOption.fromJson(item as Map<String, dynamic>))
            .toList(growable: false);

  final bool requireCallDirection, requireCampaign;
  final List<CampaignOption> campaigns;
}

class ServiceOption {
  const ServiceOption({
    required this.id,
    required this.name,
    required this.sortOrder,
  });

  final int id;
  final String name;
  final int sortOrder;

  factory ServiceOption.fromJson(Map<String, dynamic> json) => ServiceOption(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        sortOrder: (json['sort_order'] as num).toInt(),
      );
}

class AvailabilitySlot {
  const AvailabilitySlot({
    required this.startTime,
    required this.capacity,
    required this.booked,
    required this.held,
    required this.availableSpaces,
    required this.available,
  });

  final String startTime;
  final int capacity;
  final int booked;
  final int held;
  final int availableSpaces;
  final bool available;

  factory AvailabilitySlot.fromJson(Map<String, dynamic> json) =>
      AvailabilitySlot(
        startTime: json['start_time'] as String,
        capacity: (json['capacity'] as num).toInt(),
        booked: (json['booked'] as num).toInt(),
        held: (json['held'] as num).toInt(),
        availableSpaces: (json['available_spaces'] as num).toInt(),
        available: json['available'] as bool,
      );
}

class Availability {
  const Availability({
    required this.branchId,
    required this.date,
    required this.isOpen,
    required this.reason,
    required this.intervalMinutes,
    required this.capacityPerInterval,
    required this.slots,
  });

  final int branchId;
  final String date;
  final bool isOpen;
  final String? reason;
  final int? intervalMinutes;
  final int? capacityPerInterval;
  final List<AvailabilitySlot> slots;

  factory Availability.fromJson(Map<String, dynamic> json) => Availability(
        branchId: (json['branch_id'] as num).toInt(),
        date: json['date'] as String,
        isOpen: json['is_open'] as bool,
        reason: json['reason'] as String?,
        intervalMinutes: (json['interval_minutes'] as num?)?.toInt(),
        capacityPerInterval: (json['capacity_per_interval'] as num?)?.toInt(),
        slots: (json['slots'] as List<dynamic>)
            .map((item) =>
                AvailabilitySlot.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
      );
}

class AppointmentHold {
  const AppointmentHold({
    required this.id,
    required this.branchId,
    required this.scheduledDate,
    required this.scheduledTime,
    required this.expiresAt,
  });

  final String id;
  final int branchId;
  final String scheduledDate;
  final String scheduledTime;
  final DateTime expiresAt;

  factory AppointmentHold.fromJson(Map<String, dynamic> json) =>
      AppointmentHold(
        id: json['id'] as String,
        branchId: (json['branch_id'] as num).toInt(),
        scheduledDate: json['scheduled_date'] as String,
        scheduledTime: json['scheduled_time'] as String,
        expiresAt: DateTime.parse(json['expires_at'] as String),
      );
}

class AppointmentCreated {
  const AppointmentCreated({
    required this.id,
    required this.scheduledDate,
    required this.scheduledTime,
    required this.status,
  });

  final int id;
  final String scheduledDate;
  final String scheduledTime;
  final String status;

  factory AppointmentCreated.fromJson(Map<String, dynamic> json) =>
      AppointmentCreated(
        id: (json['id'] as num).toInt(),
        scheduledDate: json['scheduled_date'] as String,
        scheduledTime: json['scheduled_time'] as String,
        status: json['status'] as String,
      );
}

class CitasApi {
  CitasApi()
      : _baseUri = Uri.parse(
          const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: 'http://127.0.0.1:8000',
          ),
        );

  static const _tokenKey = 'citas_motos_v2_access_token';
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    webOptions: WebOptions(useSessionStorage: true),
  );

  final Uri _baseUri;
  final http.Client _http = http.Client();
  String? _accessToken;

  bool get hasSession => _accessToken != null;

  Future<void> restoreSession() async {
    _accessToken = await _storage.read(key: _tokenKey);
  }

  Future<ApiUser> login(String username, String password) async {
    final data = await _send(
      'POST',
      '/api/v1/auth/token',
      body: {'username': username, 'password': password},
      authenticated: false,
    );
    _accessToken = data['access_token'] as String;
    await _storage.write(key: _tokenKey, value: _accessToken);
    return currentUser();
  }

  Future<ApiUser> currentUser() async {
    final data = await _send('GET', '/api/v1/auth/me');
    return ApiUser.fromJson(data);
  }

  Future<ApiUser> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/auth/change-password',
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
    _accessToken = data['access_token'] as String;
    await _storage.write(key: _tokenKey, value: _accessToken);
    return currentUser();
  }

  Future<void> logout() async {
    _accessToken = null;
    await _storage.delete(key: _tokenKey);
  }

  Future<List<BranchOption>> getBranches() async {
    final data = await _sendList('GET', '/api/v1/branches');
    return data
        .map((item) => BranchOption.fromJson(item))
        .toList(growable: false);
  }

  Future<List<ServiceOption>> getServiceLevel1() async =>
      _serviceOptions('/api/v1/catalog/levels/1');

  Future<List<ServiceOption>> getServiceLevel2(int level1Id) async =>
      _serviceOptions(
        '/api/v1/catalog/levels/2',
        query: {'level_1_id': '$level1Id'},
      );

  Future<List<ServiceOption>> getServiceLevel3(int level2Id) async =>
      _serviceOptions(
        '/api/v1/catalog/levels/3',
        query: {'level_2_id': '$level2Id'},
      );

  Future<List<ServiceOption>> _serviceOptions(
    String path, {
    Map<String, String> query = const {},
  }) async {
    final data = await _sendList('GET', path, query: query);
    return data
        .map((item) => ServiceOption.fromJson(item))
        .toList(growable: false);
  }

  Future<BookingOptions> getBookingOptions() async =>
      BookingOptions.fromJson(await _send('GET', '/api/v1/booking-options'));

  Future<BookingOptions> getAdminBookingOptions() async =>
      BookingOptions.fromJson(await _send('GET', '/api/v1/admin/booking-options'));

  Future<void> saveBookingSettings(bool requireDirection, bool requireCampaign) async {
    await _send('PUT', '/api/v1/admin/booking-options/settings', body: {
      'require_call_direction': requireDirection,
      'require_campaign': requireCampaign,
    });
  }

  Future<void> createCampaign(String name) async {
    await _send('POST', '/api/v1/admin/booking-options/campaigns',
        body: {'name': name, 'sort_order': 0});
  }

  Future<void> renameCampaign(CampaignOption campaign, String name) async {
    await _send('PUT', '/api/v1/admin/booking-options/campaigns/${campaign.id}',
        body: {'name': name, 'sort_order': campaign.sortOrder});
  }

  Future<void> setCampaignActive(int id, bool active) async {
    await _send('PATCH', '/api/v1/admin/booking-options/campaigns/$id/active',
        query: {'active': '$active'});
  }

  Future<Availability> getAvailability(int branchId, DateTime date) async {
    final data = await _send(
      'GET',
      '/api/v1/availability',
      query: {
        'branch_id': '$branchId',
        'date': _formatDate(date),
      },
    );
    return Availability.fromJson(data);
  }

  Future<AppointmentHold> createHold({
    required int branchId,
    required DateTime date,
    required String time,
  }) async {
    final data = await _send(
      'POST',
      '/api/v1/appointments/holds',
      body: {
        'branch_id': branchId,
        'scheduled_date': _formatDate(date),
        'scheduled_time': time,
      },
    );
    return AppointmentHold.fromJson(data);
  }

  Future<void> releaseHold(String holdId) async {
    await _send(
      'DELETE',
      '/api/v1/appointments/holds/$holdId',
      expectedEmptyResponse: true,
    );
  }

  Future<AppointmentCreated> createAppointment(
    Map<String, dynamic> payload,
  ) async {
    final data = await _send(
      'POST',
      '/api/v1/appointments',
      body: payload,
    );
    return AppointmentCreated.fromJson(data);
  }

  Future<List<Map<String, dynamic>>> getSchedules(int branchId) =>
      _sendList('GET', '/api/v1/admin/branches/$branchId/schedules');

  Future<void> saveSchedule(int branchId, Map<String, dynamic> payload) async {
    await _send('PUT', '/api/v1/admin/branches/$branchId/schedule', body: payload);
  }

  Future<List<Map<String, dynamic>>> getClosures(int branchId) =>
      _sendList('GET', '/api/v1/admin/branches/$branchId/closures');

  Future<void> addClosure(int branchId, String date, String? reason) async {
    await _send('POST', '/api/v1/admin/branches/$branchId/closures',
        body: {'closure_date': date, 'reason': reason});
  }

  Future<void> deleteClosure(int branchId, int closureId) async {
    await _send('DELETE', '/api/v1/admin/branches/$branchId/closures/$closureId',
        expectedEmptyResponse: true);
  }

  Future<PlannerData> getPlanner(int branchId) async =>
      PlannerData.fromJson(await _send(
        'GET',
        '/api/v1/planner',
        query: {'branch_id': '$branchId'},
      ));

  Future<AppointmentSearchPage> searchAppointments(String query,
      {int limit = 20, int offset = 0}) async =>
      AppointmentSearchPage.fromJson(await _send(
        'GET',
        '/api/v1/appointments/search',
        query: {'query': query, 'limit': '$limit', 'offset': '$offset'},
      ));

  Future<void> cancelAppointment(int id, String? reason) async {
    await _send('POST', '/api/v1/appointments/$id/cancel',
        body: {'cancellation_reason': reason});
  }

  Future<AppointmentCreated> rescheduleAppointment(
          int id, String holdId) async =>
      AppointmentCreated.fromJson(await _send(
        'POST',
        '/api/v1/appointments/$id/reschedule',
        body: {'hold_id': holdId},
      ));

  Future<void> updateAppointment(int id, Map<String, dynamic> payload) async {
    await _send('PATCH', '/api/v1/appointments/$id', body: payload);
  }

  Future<List<ManagedUser>> getUsers() async =>
      (await _sendList('GET', '/api/v1/admin/users'))
          .map(ManagedUser.fromJson).toList(growable: false);

  Future<String> createUser({required String username,
      required String displayName, required String role,
      required bool canExport}) async {
    final result = await _send('POST', '/api/v1/admin/users', body: {
      'username': username, 'display_name': displayName,
      'role': role, 'can_export': canExport,
    });
    return result['temporary_password'] as String;
  }

  Future<String> resetUserPassword(int id) async {
    final result = await _send('POST',
        '/api/v1/admin/users/$id/temporary-password');
    return result['temporary_password'] as String;
  }

  Future<void> updateUserAccess(int id, String role, bool canExport) async {
    await _send('PATCH', '/api/v1/admin/users/$id/access',
        body: {'role': role, 'can_export': canExport});
  }

  Future<void> setUserActive(int id, bool active) async {
    await _send('PATCH', '/api/v1/admin/users/$id/active',
        body: {'is_active': active});
  }

  Future<void> exportAppointments(Map<String, String> filters) async {
    final uri = _baseUri.resolve('/api/v1/exports/appointments')
        .replace(queryParameters: filters.isEmpty ? null : filters);
    late http.Response response;
    try {
      response = await _http.get(uri, headers: _headers());
    } on http.ClientException catch (error) {
      throw ApiException(0, 'No se pudo conectar con el API: $error');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(response.statusCode, _errorMessage(response));
    }
    saveExcelFile(response.bodyBytes,
        'citas_motos_${plannerDate(limaToday())}.xlsx');
  }

  Future<List<CatalogEntry>> getCatalogEntries(int level) async =>
      (await _sendList('GET', '/api/v1/admin/catalog/levels/$level'))
          .map(CatalogEntry.fromJson).toList(growable: false);

  Future<void> createCatalogEntry(int level, String name, int order,
      int? parentId) async {
    await _send('POST', '/api/v1/admin/catalog/levels/$level', body: {
      'name': name, 'sort_order': order, 'parent_id': parentId,
    });
  }

  Future<void> updateCatalogEntry(int level, CatalogEntry entry,
      String name, int order, bool active) async {
    await _send('PATCH', '/api/v1/admin/catalog/levels/$level/${entry.id}',
        body: {'name': name, 'sort_order': order, 'is_active': active});
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
    bool authenticated = true,
    bool expectedEmptyResponse = false,
  }) async {
    final uri = _baseUri.resolve(path).replace(
          queryParameters: query.isEmpty ? null : query,
        );
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) headers['Content-Type'] = 'application/json';
    if (authenticated && _accessToken != null) {
      headers['Authorization'] = 'Bearer $_accessToken';
    }

    late http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _http.get(uri, headers: headers);
          break;
        case 'POST':
          response = await _http.post(
            uri,
            headers: headers,
            body: body == null ? null : jsonEncode(body),
          );
          break;
        case 'PUT':
          response = await _http.put(uri, headers: headers,
              body: body == null ? null : jsonEncode(body));
          break;
        case 'PATCH':
          response = await _http.patch(
            uri,
            headers: headers,
            body: body == null ? null : jsonEncode(body),
          );
          break;
        case 'DELETE':
          response = await _http.delete(uri, headers: headers);
          break;
        default:
          throw ArgumentError.value(
              method, 'method', 'Unsupported HTTP method');
      }
    } on http.ClientException catch (error) {
      throw ApiException(0, 'No se pudo conectar con el API: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(response.statusCode, _errorMessage(response));
    }
    if (expectedEmptyResponse || response.body.isEmpty) {
      return <String, dynamic>{};
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic>) return decoded;
    throw const ApiException(500, 'El API devolvió una respuesta inesperada.');
  }

  Future<List<Map<String, dynamic>>> _sendList(
    String method,
    String path, {
    Map<String, String> query = const {},
  }) async {
    final uri = _baseUri.resolve(path).replace(
          queryParameters: query.isEmpty ? null : query,
        );
    late http.Response response;
    try {
      response = await _http.get(uri, headers: _headers());
    } on http.ClientException catch (error) {
      throw ApiException(0, 'No se pudo conectar con el API: $error');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(response.statusCode, _errorMessage(response));
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      throw const ApiException(
          500, 'El API devolvió una respuesta inesperada.');
    }
    return decoded.cast<Map<String, dynamic>>();
  }

  Map<String, String> _headers() => {
        'Accept': 'application/json',
        if (_accessToken != null) 'Authorization': 'Bearer $_accessToken',
      };

  String _errorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final detail = decoded is Map<String, dynamic> ? decoded['detail'] : null;
      if (detail is String) return detail;
      if (detail is List) {
        return detail.map((item) => item.toString()).join('\n');
      }
    } catch (_) {
      // Use the HTTP status when the body isn't JSON.
    }
    return 'Error del API (${response.statusCode}).';
  }

  static String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  void dispose() => _http.close();
}

DateTime limaToday() {
  final now = DateTime.now().toUtc().subtract(const Duration(hours: 5));
  return DateTime(now.year, now.month, now.day);
}

String plannerDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class PlannerAppointment {
  PlannerAppointment(this.values);
  final Map<String, dynamic> values;
  int get id => (values['id'] as num).toInt();
  int get branchId => (values['branch_id'] as num).toInt();
  String text(String key) => values[key]?.toString() ?? '';
  String get plate => text('plate');
  String get date => text('scheduled_date');
  String get time {
    final value = text('scheduled_time');
    return value.length >= 5 ? value.substring(0, 5) : 'Sin hora';
  }
  String get summary => [
        'Cita #$id · $plate',
        if (text('legacy_id_lg').isNotEmpty)
          'ID histórico: ${text('legacy_id_lg')}',
        if (text('branch_name').isNotEmpty) 'Sede: ${text('branch_name')}',
        '$date · $time',
        if (text('status').isNotEmpty) 'Estado: ${text('status')}',
        if (text('rescheduled_from_appointment_id').isNotEmpty)
          'Reprogramada desde cita #${text('rescheduled_from_appointment_id')}',
        'Cliente: ${text('customer_name')}',
        'Teléfono: ${text('phone')}',
        'DNI: ${text('document_number')}',
        'Correo: ${text('email')}',
        'Vehículo: ${text('vehicle_model')} ${text('vehicle_type')}',
        [for (var i = 1; i <= 3; i++) text('service_level_${i}_snapshot')]
            .where((s) => s.isNotEmpty)
            .join(' → '),
        if (text('call_direction').isNotEmpty)
          'Llamada: ${text('call_direction') == 'inbound' ? 'Entrante' : 'Saliente'}',
        if (text('campaign_snapshot').isNotEmpty)
          'Campaña: ${text('campaign_snapshot')}',
        if (text('comments').isNotEmpty) 'Comentarios: ${text('comments')}',
      ].join('\n');
}

class AppointmentSearchPage {
  AppointmentSearchPage.fromJson(Map<String, dynamic> json)
      : items = (json['items'] as List)
            .map((item) => PlannerAppointment(item as Map<String, dynamic>))
            .toList(growable: false),
        total = (json['total'] as num).toInt(),
        hasMore = json['has_more'] as bool;

  final List<PlannerAppointment> items;
  final int total;
  final bool hasMore;
}

class ManagedUser {
  ManagedUser.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        username = json['username'] as String,
        displayName = json['display_name'] as String,
        role = json['role'] as String,
        canExport = json['can_export'] as bool,
        isActive = json['is_active'] as bool,
        mustChangePassword = json['must_change_password'] as bool;

  final int id;
  final String username, displayName, role;
  final bool canExport, isActive, mustChangePassword;
}

class CatalogEntry {
  CatalogEntry.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        parentId = (json['parent_id'] as num?)?.toInt(),
        name = json['name'] as String,
        sortOrder = (json['sort_order'] as num).toInt(),
        isActive = json['is_active'] as bool;

  final int id, sortOrder;
  final int? parentId;
  final String name;
  final bool isActive;
}

typedef LunchPeriod = ({String start, String end});

Map<int, LunchPeriod> lunchPeriodsFromJson(Object? value) => {
  for (final item in (value as List? ?? const []).cast<Map<String, dynamic>>())
    (item['space'] as num).toInt(): (
      start: (item['start'] as String).substring(0, 5),
      end: (item['end'] as String).substring(0, 5),
    ),
};

class PlannerSlot {
  PlannerSlot.fromJson(Map<String, dynamic> json)
      : time = (json['start_time'] as String).substring(0, 5),
        capacity = (json['capacity'] as num).toInt(),
        held = (json['held'] as num).toInt(),
        free = (json['available_spaces'] as num).toInt(),
        bookable = json['bookable'] as bool,
        lunchPeriods = lunchPeriodsFromJson(json['lunch_periods']),
        appointments = (json['appointments'] as List)
            .map((a) => PlannerAppointment(a as Map<String, dynamic>))
            .toList();
  final String time;
  final int capacity, held, free;
  final bool bookable;
  final List<PlannerAppointment> appointments;
  final Map<int, LunchPeriod> lunchPeriods;
}

class PlannerDay {
  PlannerDay.fromJson(Map<String, dynamic> json)
      : date = DateTime.parse(json['date'] as String),
        reason = json['reason'] as String?,
        total = (json['total'] as num).toInt(),
        slots = (json['slots'] as List)
            .map((s) => PlannerSlot.fromJson(s as Map<String, dynamic>))
            .toList();
  final DateTime date;
  final String? reason;
  final int total;
  final List<PlannerSlot> slots;
}

class PlannerData {
  PlannerData.fromJson(Map<String, dynamic> json)
      : lunchWarnings = (json['lunch_warnings'] as List? ?? const []).cast<String>(),
        days = (json['days'] as List)
            .map((d) => PlannerDay.fromJson(d as Map<String, dynamic>))
            .toList();
  final List<PlannerDay> days;
  final List<String> lunchWarnings;
}

