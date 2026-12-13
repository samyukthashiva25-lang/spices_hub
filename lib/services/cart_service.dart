import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'backend_service.dart';
import 'session_manager.dart';

class CartItem {
  final String productId;
  final String productName;
  final String? imagePath;
  final String variantWeight;
  final double price;
  int quantity;

  CartItem({
    required this.productId,
    required this.productName,
    this.imagePath,
    required this.variantWeight,
    required this.price,
    required this.quantity,
  });

  /// Matches the server's merge key: same product and same weight.
  String get uniqueCartKey => '${productId}_$variantWeight';

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      productId: json['productid']?.toString() ?? '',
      productName: json['productname']?.toString() ?? '',
      imagePath: json['imagepath']?.toString(),
      variantWeight: json['selectedweight']?.toString() ?? '',
      price: _toDouble(json['priceperunit']),
      quantity: _toInt(json['quantity'], fallback: 1),
    );
  }

  static double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString().replaceAll(RegExp(r'[^0-9.]'), '') ?? '') ?? 0.0;
  }

  static int _toInt(dynamic v, {int fallback = 0}) {
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }
}

/// Vendor cart. The server is the source of truth for prices and totals; the local
/// copy is updated optimistically and then replaced with the server's response.
class CartService extends ChangeNotifier {
  static final CartService _instance = CartService._internal();
  factory CartService() => _instance;
  CartService._internal();

  static const String _cartRoot = '$apiRoot/cart';

  /// Tax rate the server applies at checkout.
  double get taxRate => 0.05;

  final Map<String, CartItem> _items = {};

  List<CartItem> get items => _items.values.toList();

  /// Pre-tax subtotal.
  double get totalCartAmount =>
      _items.values.fold(0.0, (sum, item) => sum + item.price * item.quantity);

  /// Number of distinct lines in the cart.
  int get totalItemCount => _items.length;

  Map<String, String> get _headers {
    final token = SessionManager.instance.token;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  String _uidOrThrow() {
    final uid = SessionManager.instance.uid;
    if (uid == null || uid.isEmpty) {
      throw ApiException('Your session has ended. Please log in again.', statusCode: 401);
    }
    return Uri.encodeComponent(uid);
  }

  Future<Map<String, dynamic>?> _call(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(apiTimeout);
    } on TimeoutException {
      throw ApiException('The server took too long to respond. Please try again.');
    } catch (_) {
      throw ApiException('Could not reach the server. Check your internet connection.');
    }
    final body = BackendService.decodeResponse(response);
    return body is Map ? Map<String, dynamic>.from(body) : null;
  }

  void _applyServerCart(Map<String, dynamic>? data) {
    if (data == null) return;
    _items.clear();
    final rawItems = data['items'];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is Map) {
          final item = CartItem.fromJson(Map<String, dynamic>.from(raw));
          _items[item.uniqueCartKey] = item;
        }
      }
    }
    notifyListeners();
  }

  /// Loads the cart from the server, replacing local state.
  Future<void> fetchCartFromBackend() async {
    try {
      final uid = _uidOrThrow();
      _applyServerCart(await _call(() => http.get(Uri.parse('$_cartRoot/$uid'), headers: _headers)));
    } catch (e) {
      debugPrint('Cart fetch failed: $e');
    }
  }

  /// Adds a product variant. Throws [ApiException] if the server rejects it; the
  /// local cart is resynced either way.
  Future<void> addToCart({
    required String productId,
    required String productName,
    required String? imagePath,
    required Map<String, dynamic> variant,
    required int quantity,
  }) async {
    if (quantity <= 0) return;
    final String weight = variant['weight']?.toString() ?? '';
    final double price = CartItem._toDouble(variant['price']);
    final String key = '${productId}_$weight';

    final existing = _items[key];
    if (existing != null) {
      existing.quantity += quantity;
    } else {
      _items[key] = CartItem(
        productId: productId,
        productName: productName,
        imagePath: imagePath,
        variantWeight: weight,
        price: price,
        quantity: quantity,
      );
    }
    notifyListeners();

    final bool isInlineImage = imagePath?.startsWith('data:') ?? false;
    try {
      final uid = _uidOrThrow();
      _applyServerCart(await _call(() => http.post(
            Uri.parse('$_cartRoot/$uid/add'),
            headers: _headers,
            body: jsonEncode({
              'productId': productId,
              'productName': productName,
              'imagePath': isInlineImage ? null : imagePath,
              'selectedWeight': weight,
              'quantity': quantity,
            }),
          )));
    } catch (e) {
      await fetchCartFromBackend();
      rethrow;
    }
  }

  Future<void> updateQuantity(String uniqueKey, int newQuantity) async {
    final item = _items[uniqueKey];
    if (item == null) return;

    if (newQuantity <= 0) {
      await removeItem(uniqueKey);
      return;
    }

    item.quantity = newQuantity;
    notifyListeners();
    await _syncQuantity(item, newQuantity);
  }

  Future<void> removeFromCart(String uniqueKey) => removeItem(uniqueKey);

  Future<void> removeItem(String uniqueKey) async {
    final item = _items.remove(uniqueKey);
    if (item == null) return;
    notifyListeners();
    await _syncQuantity(item, 0);
  }

  Future<void> _syncQuantity(CartItem item, int quantity) async {
    try {
      final uid = _uidOrThrow();
      _applyServerCart(await _call(() => http.put(
            Uri.parse('$_cartRoot/$uid/update'),
            headers: _headers,
            body: jsonEncode({
              'productId': item.productId,
              'selectedWeight': item.variantWeight,
              'quantity': quantity,
            }),
          )));
    } catch (e) {
      debugPrint('Cart update failed: $e');
      await fetchCartFromBackend();
    }
  }

  /// Empties the cart locally and on the server.
  Future<void> clearCart() async {
    clearLocal();
    try {
      final uid = _uidOrThrow();
      await _call(() => http.delete(Uri.parse('$_cartRoot/$uid/clear'), headers: _headers));
    } catch (e) {
      debugPrint('Cart clear failed: $e');
    }
  }

  /// Clears local state only (after checkout or logout).
  void clearLocal() {
    _items.clear();
    notifyListeners();
  }
}
