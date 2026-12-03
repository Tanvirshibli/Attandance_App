import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/api_result.dart';
import '../models/pos_models.dart';
import 'auth_service.dart';
import 'endpoint_config_service.dart';

/// POS Invoice / POS Challan data, fetched through the HRM gateway.
///
/// These screens are restricted to sales people and depot in-charges. The
/// phone holds an HRM token only, and HRM is the component that decides what
/// this user may see: it checks the `posOrder.read` permission, derives a
/// sales scope from the user's HR record, and then calls the sales application
/// on the phone's behalf.
///
/// Calling the sales host directly would bypass all of that, which is why the
/// old guard-free `/api/public/feed-orders/pos` paths are no longer used here.
class PosService {
  PosService({
    EndpointConfigService? configService,
    AuthService? authService,
    http.Client? client,
  })  : _configService = configService ?? EndpointConfigService.instance,
        _authService = authService ?? AuthService(),
        _client = client ?? http.Client();

  final EndpointConfigService _configService;
  final AuthService _authService;
  final http.Client _client;

  static const String _userAgent = 'PPHLAttendance/2.6 (Android; Flutter)';

  String get _hrmBase =>
      AppConfig.backendApiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Future<String> _url(String key, String fallbackPath) async {
    final resolved = await _configService.resolveUrl(key);
    if (resolved != null && resolved.isNotEmpty) return resolved;

    return '$_hrmBase$fallbackPath';
  }

  Future<Map<String, String>> _headers() async {
    final token = await _authService.getToken();

    return {
      'Accept': 'application/json',
      'User-Agent': _userAgent,
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<ApiResult<PosOrdersPage>> getOrders({
    String? sectorName,
    String? salesPerson,
    String? category,
    int? categoryId,
    int? subCategoryId,
    int? childCategoryId,
    DateTime? startDate,
    DateTime? endDate,
    int page = 1,
    int limit = 20,
  }) async {
    final query = <String, String>{
      'page': '$page',
      'limit': '$limit',
    };

    if (sectorName != null && sectorName.trim().isNotEmpty) {
      query['sectorName'] = sectorName.trim();
    }
    if (salesPerson != null && salesPerson.trim().isNotEmpty) {
      query['salesPerson'] = salesPerson.trim();
    }
    if (category != null && category.trim().isNotEmpty) {
      query['category'] = category.trim();
    }
    if (categoryId != null) query['categoryId'] = '$categoryId';
    if (subCategoryId != null) query['subCategoryId'] = '$subCategoryId';
    if (childCategoryId != null) query['childCategoryId'] = '$childCategoryId';
    if (startDate != null) query['startDate'] = _dateOnly(startDate);
    if (endDate != null) query['endDate'] = _dateOnly(endDate);

    final url = Uri.parse(
      await _url('sales.pos.orders', '/api/v1/mobile/sales/pos/orders'),
    ).replace(queryParameters: query);

    final decoded = await _getJson(url);
    if (!decoded.success) {
      return ApiResult.fail(decoded.message ?? 'Could not load orders.',
          statusCode: decoded.statusCode);
    }

    final map = decoded.data;
    if (map == null) {
      return ApiResult.fail('Invalid orders payload.');
    }

    final data = map['data'];
    final meta = map['meta'];

    return ApiResult.ok(
      PosOrdersPage(
        orders: data is List
            ? data
                .whereType<Map>()
                .map((e) => PosOrderSummary.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : const [],
        meta: meta is Map
            ? PosOrdersMeta.fromJson(Map<String, dynamic>.from(meta))
            : const PosOrdersMeta(),
      ),
    );
  }

  Future<ApiResult<PosOrderDetail>> getOrder(int id) async {
    final url = Uri.parse(
      await _url('sales.pos.order', '/api/v1/mobile/sales/pos/orders/$id'),
    );

    final decoded = await _getJson(url);
    if (!decoded.success) {
      return ApiResult.fail(decoded.message ?? 'Could not load the order.',
          statusCode: decoded.statusCode);
    }

    final map = decoded.data;
    final data = map?['data'];
    if (data is! Map) {
      return ApiResult.fail('Invalid order payload.');
    }

    return ApiResult.ok(PosOrderDetail.fromJson(Map<String, dynamic>.from(data)));
  }

  Future<ApiResult<List<PosSector>>> getSectors() async {
    final url = Uri.parse(
      await _url('sales.pos.sectors', '/api/v1/mobile/sales/pos/sectors'),
    );

    return _getList(url, PosSector.fromJson, 'Could not load sales points.');
  }

  Future<ApiResult<List<PosCategory>>> getCategories() async {
    final url = Uri.parse(
      await _url('sales.pos.categories', '/api/v1/mobile/sales/pos/categories'),
    );

    return _getList(url, PosCategory.fromJson, 'Could not load categories.');
  }

  Future<ApiResult<List<T>>> _getList<T>(
    Uri url,
    T Function(Map<String, dynamic>) fromJson,
    String failureMessage,
  ) async {
    final decoded = await _getJson(url);
    if (!decoded.success) {
      return ApiResult.fail(decoded.message ?? failureMessage,
          statusCode: decoded.statusCode);
    }

    final data = decoded.data?['data'];
    if (data is! List) {
      return ApiResult.fail('Invalid response payload.');
    }

    return ApiResult.ok(
      data
          .whereType<Map>()
          .map((e) => fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Future<ApiResult<Map<String, dynamic>>> _getJson(Uri url) async {
    try {
      final response = await _client
          .get(url, headers: await _headers())
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 401) {
        return ApiResult.fail(
          'Your session has expired. Please sign in again.',
          statusCode: 401,
        );
      }

      if (response.statusCode == 403) {
        // HRM answers 403 when the user has no permission or no sales scope.
        // The server's own wording is more useful than a generic message.
        final message = _messageOf(response.body);
        return ApiResult.fail(
          message ?? 'You do not have access to sales orders.',
          statusCode: 403,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return ApiResult.fail(
          'Request failed (${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return ApiResult.fail('Invalid response.');
      }

      final map = Map<String, dynamic>.from(decoded);
      if (map['success'] == false) {
        return ApiResult.fail(
          map['message']?.toString() ?? 'Request failed.',
          statusCode: response.statusCode,
        );
      }

      return ApiResult.ok(map, statusCode: response.statusCode);
    } catch (error) {
      return ApiResult.fail('Network error: $error');
    }
  }

  static String? _messageOf(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['message'] != null) {
        return decoded['message'].toString();
      }
    } catch (_) {
      // Not JSON — fall through to the caller's default wording.
    }
    return null;
  }

  static String _dateOnly(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}
