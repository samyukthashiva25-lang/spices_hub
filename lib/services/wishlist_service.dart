import 'dart:convert';

import 'package:flutter/material.dart';

/// Central state notifier engine broadcasting realtime mutations to your active layouts
class WishlistService extends ValueNotifier<List<Map<String, dynamic>>> {
  WishlistService._privateConstructor() : super([]);
  
  static final WishlistService instance = WishlistService._privateConstructor();

  /// Exposes the current read-only snapshot list matching standard collection abstractions
  List<Map<String, dynamic>> get items => value;

  void addToWishlist(Map<dynamic, dynamic> product, String variantDisplay) {
    final String targetId = product['id']?.toString() ?? '';
    
    // Check if item already exists to prevent duplicate entries
    final bool alreadyExists = value.any((element) => element['id'] == targetId);
    
    if (!alreadyExists) {
      // Create a shallow copy collection array to trigger ValueNotifier lifecycle hooks
      value = [
        ...value,
        {
          "id": targetId,
          "name": product['productname'] ?? 'Unnamed Spice',
          "type": variantDisplay,
          "price": _displayPrice(product), 
          "image": product['images'] ?? '',
        }
      ];
    }
  }

  /// Uses an explicit "price" if present, otherwise the first variant's price.
  static String _displayPrice(Map<dynamic, dynamic> product) {
    dynamic raw = product['price'];
    if (raw == null) {
      try {
        final variants = jsonDecode(product['variant']?.toString() ?? '');
        if (variants is List && variants.isNotEmpty && variants.first is Map) {
          raw = (variants.first as Map)['price'];
        }
      } on FormatException {
        raw = null;
      }
    }
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return '₹0';
    return text.startsWith('₹') ? text : '₹$text';
  }

  void clear() {
    value = [];
  }

  void removeFromWishlist(String id) {
    // Re-assign value array without the specified item to fire notifications safely
    value = value.where((element) => element['id'] != id).toList();
  }
}