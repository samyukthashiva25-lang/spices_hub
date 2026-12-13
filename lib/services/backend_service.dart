import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'session_manager.dart';

/// Error raised for any failed API call. [message] is safe to show to the user.
class ApiException implements Exception {
  final int? statusCode;
  final String message;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Thin client for the Spices Hub REST API. Every call attaches the session token.
class BackendService {
  Map<String, String> get _headers {
    final token = SessionManager.instance.token;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Uri _uri(String path) => Uri.parse('$apiRoot$path');

  Future<dynamic> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(apiTimeout);
    } on TimeoutException {
      throw ApiException('The server took too long to respond. Please try again.');
    } catch (_) {
      throw ApiException('Could not reach the server. Check your internet connection.');
    }
    return decodeResponse(response);
  }

  /// Decodes a JSON body on success, or throws [ApiException] with the server's "error" message.
  static dynamic decodeResponse(http.Response response) {
    dynamic body;
    if (response.body.isNotEmpty) {
      try {
        body = jsonDecode(response.body);
      } on FormatException {
        body = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    String message;
    if (body is Map && body['error'] != null) {
      message = body['error'].toString();
    } else if (response.statusCode == 401) {
      message = 'Your session has expired. Please log in again.';
    } else if (response.statusCode == 403) {
      message = 'You do not have access to this action.';
    } else {
      message = 'Request failed (${response.statusCode}). Please try again.';
    }
    throw ApiException(message, statusCode: response.statusCode);
  }

  // ==========================
  // USER & AUTHENTICATION
  // ==========================

  /// Returns the user profile plus a "token" field. Pass the result to
  /// [SessionManager.startSession].
  Future<Map<String, dynamic>> loginUser(String phonenumber, String password) async {
    final result = await _send(() => http.post(
          _uri('/users/login'),
          headers: _headers,
          body: jsonEncode({'phonenumber': phonenumber, 'password': password}),
        ));
    if (result is! Map<String, dynamic> || result['uid'] == null || result['token'] == null) {
      throw ApiException('Unexpected response from the server. Please try again.');
    }
    return result;
  }

  Future<void> registerUser(Map<String, dynamic> userData) async {
    await _send(() => http.post(
          _uri('/users/register'),
          headers: _headers,
          body: jsonEncode(userData),
        ));
  }

  /// Returns 'APPROVED', 'PENDING', 'REJECTED', 'INACTIVE', 'NOT_FOUND' or 'ERROR'.
  Future<String> checkApprovalStatus(String uid) async {
    try {
      final result = await _send(() => http.get(
            _uri('/users/check-status/${Uri.encodeComponent(uid)}'),
            headers: _headers,
          ));
      return (result is Map ? result['status']?.toString() : null)?.toUpperCase() ?? 'APPROVED';
    } on ApiException catch (e) {
      if (e.statusCode == 404) return 'NOT_FOUND';
      return 'ERROR';
    }
  }

  Future<Map<String, dynamic>> getUserProfile(String uid) async {
    final result = await _send(() => http.get(
          _uri('/users/profile/${Uri.encodeComponent(uid)}'),
          headers: _headers,
        ));
    return Map<String, dynamic>.from(result as Map);
  }

  // ==========================
  // PRODUCTS
  // ==========================

  Future<List<dynamic>> getAllSpices() async {
    final result = await _send(() => http.get(_uri('/products/all'), headers: _headers));
    return result is List ? result : <dynamic>[];
  }

  // ==========================
  // ORDERS
  // ==========================

  Future<List<dynamic>> getUserOrderHistory(String uid) async {
    final result = await _send(() => http.get(
          _uri('/orders/user/${Uri.encodeComponent(uid)}'),
          headers: _headers,
        ));
    return result is List ? result : <dynamic>[];
  }

  /// Places an order from the server-side cart. [paymentMethod] is 'COD' or 'CREDIT_LIMIT'.
  Future<Map<String, dynamic>> checkout(
    String uid, {
    required String shippingAddress,
    required String paymentMethod,
  }) async {
    final result = await _send(() => http.post(
          _uri('/orders/checkout/${Uri.encodeComponent(uid)}'),
          headers: _headers,
          body: jsonEncode({
            'shippingAddress': shippingAddress,
            'paymentMethod': paymentMethod,
          }),
        ));
    return Map<String, dynamic>.from(result as Map);
  }
}
