import 'dart:convert';

/// Pure parsing and formatting helpers shared by the UI. They never throw:
/// server data is treated as untrusted and malformed values fall back to
/// safe defaults.

/// Parses a monetary or numeric value that may arrive as a number, a numeric
/// string ("120", "120.00") or a decorated string ("₹1,200"). Returns 0 when
/// nothing numeric can be extracted.
double parseAmount(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.isFinite ? value.toDouble() : 0;
  final cleaned = value.toString().replaceAll(RegExp(r'[^0-9.\-]'), '');
  if (cleaned.isEmpty) return 0;
  final parsed = double.tryParse(cleaned);
  return (parsed == null || !parsed.isFinite) ? 0 : parsed;
}

/// Parses an integer value (number or numeric string), falling back to [fallback].
int parseInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.round() : fallback;
  final cleaned = value.toString().replaceAll(RegExp(r'[^0-9\-]'), '');
  return int.tryParse(cleaned) ?? fallback;
}

/// Returns a trimmed string for [value], or [fallback] if it is null or blank.
String asText(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

/// Formats an amount in Indian Rupees with Indian digit grouping
/// (e.g. 100000 -> "₹1,00,000"). Shows paise only when the amount is fractional.
String formatRupees(num amount) {
  final bool negative = amount < 0;
  final double abs = amount.abs().toDouble();
  final bool hasFraction = (abs - abs.truncateToDouble()).abs() >= 0.005;
  final String fixed = abs.toStringAsFixed(hasFraction ? 2 : 0);
  final parts = fixed.split('.');
  String whole = parts[0];

  if (whole.length > 3) {
    final lastThree = whole.substring(whole.length - 3);
    String rest = whole.substring(0, whole.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    whole = '${groups.join(',')},$lastThree';
  }

  final result = parts.length > 1 ? '$whole.${parts[1]}' : whole;
  return '${negative ? '-' : ''}₹$result';
}

/// Tax charged by the server: round(subtotal * rate), in whole rupees.
double computeTax(double subtotal, double rate) {
  if (subtotal <= 0 || rate <= 0) return 0;
  return (subtotal * rate).roundToDouble();
}

/// Decodes a product's `variant` field, which is normally a JSON string of
/// `[{type, weight, price, minOrder}]` but may also be an already-decoded list
/// or a single map. Malformed input yields an empty list.
List<Map<String, dynamic>> parseVariants(dynamic raw) {
  dynamic decoded = raw;
  if (raw is String) {
    if (raw.trim().isEmpty) return const [];
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return const [];
    }
  }
  if (decoded is Map) decoded = [decoded];
  if (decoded is! List) return const [];

  final variants = <Map<String, dynamic>>[];
  for (final entry in decoded) {
    if (entry is Map) {
      final variant = Map<String, dynamic>.from(entry);
      // A variant without a weight cannot be added to the cart.
      if (asText(variant['weight']).isNotEmpty) variants.add(variant);
    }
  }
  return variants;
}

/// Human readable label for a variant, e.g. "Loose · 1kg".
String variantLabel(Map<String, dynamic> variant) {
  final type = asText(variant['type']);
  final weight = asText(variant['weight']);
  if (type.isEmpty) return weight;
  if (weight.isEmpty) return type;
  return '$type · $weight';
}

/// Lowest variant price of a product, or null if it has no priced variant.
double? lowestPrice(List<Map<String, dynamic>> variants) {
  double? lowest;
  for (final v in variants) {
    final price = parseAmount(v['price']);
    if (price <= 0) continue;
    if (lowest == null || price < lowest) lowest = price;
  }
  return lowest;
}

/// Whether a catalog product is published (accepts bool or "true").
bool isPublished(Map<String, dynamic> product) {
  final value = product['ispublished'];
  return value == true || value?.toString().toLowerCase() == 'true';
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

final RegExp _legacyDate = RegExp(
  r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{1,2}):(\d{2}):(\d{2})\s+([A-Za-z+\-0-9:]+)\s+(\d{4})$',
);

/// Parses order dates from the server. Supports ISO-8601 strings, legacy Java
/// `Date.toString()` output ("Mon Jun 02 10:11:12 UTC 2026"), epoch numbers
/// (seconds or milliseconds) and Firestore-style `{seconds: ..}` maps.
/// Returns null for "N/A" or anything unparseable.
DateTime? parseOrderDate(dynamic value) {
  if (value == null) return null;

  if (value is num) {
    final n = value.toInt();
    if (n <= 0) return null;
    // Heuristic: values below 10^11 are seconds, otherwise milliseconds.
    return DateTime.fromMillisecondsSinceEpoch(n < 100000000000 ? n * 1000 : n, isUtc: true);
  }

  if (value is Map) {
    final seconds = value['seconds'] ?? value['_seconds'] ?? value['epochSecond'];
    if (seconds == null) return null;
    return parseOrderDate(parseInt(seconds));
  }

  final text = value.toString().trim();
  if (text.isEmpty || text.toUpperCase() == 'N/A') return null;

  final iso = DateTime.tryParse(text);
  if (iso != null) return iso;

  final match = _legacyDate.firstMatch(text);
  if (match != null) {
    final monthIndex = _months.indexWhere(
      (m) => m.toLowerCase() == match.group(1)!.toLowerCase(),
    );
    if (monthIndex < 0) return null;
    final year = int.parse(match.group(8)!);
    final day = int.parse(match.group(2)!);
    final hour = int.parse(match.group(3)!);
    final minute = int.parse(match.group(4)!);
    final second = int.parse(match.group(5)!);
    final zone = match.group(7)!.toUpperCase();

    final utc = DateTime.utc(year, monthIndex + 1, day, hour, minute, second);
    switch (zone) {
      case 'UTC':
      case 'GMT':
      case 'Z':
        return utc;
      case 'IST':
        return utc.subtract(const Duration(hours: 5, minutes: 30));
      default:
        // Unknown zone abbreviation: interpret as device-local wall time.
        return DateTime(year, monthIndex + 1, day, hour, minute, second);
    }
  }

  final epoch = int.tryParse(text);
  if (epoch != null) return parseOrderDate(epoch);
  return null;
}

/// Formats a parsed date in the device's local time, e.g. "02 Jun 2026, 3:41 PM".
String formatDateTime(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '$day ${_months[local.month - 1]} ${local.year}, $hour12:$minute $period';
}

/// Formats a raw order date value, or returns [fallback] if it cannot be parsed.
String formatOrderDate(dynamic value, {String fallback = 'Date unavailable'}) {
  final parsed = parseOrderDate(value);
  return parsed == null ? fallback : formatDateTime(parsed);
}

/// Product categories offered as filters (name, emoji).
const List<(String, String)> kProductCategories = [
  ('Spices', '🌶️'),
  ('Nuts', '🥜'),
  ('Seeds', '🌱'),
  ('Dry Fruits', '🍇'),
  ('Herbs', '🌿'),
  ('Blends', '🍲'),
];

/// Normalises a raw catalog response into published product maps.
List<Map<String, dynamic>> publishedProducts(List<dynamic> raw) {
  return raw
      .whereType<Map>()
      .map((p) => Map<String, dynamic>.from(p))
      .where(isPublished)
      .toList();
}

/// Filters products by category (case-insensitive exact match) and a search
/// query matched against name and tags.
List<Map<String, dynamic>> filterProducts(
  List<Map<String, dynamic>> products, {
  String category = '',
  String query = '',
}) {
  final cat = category.trim().toLowerCase();
  final q = query.trim().toLowerCase();
  return products.where((p) {
    if (cat.isNotEmpty && asText(p['category']).toLowerCase() != cat) return false;
    if (q.isNotEmpty) {
      final name = asText(p['productname']).toLowerCase();
      final tags = asText(p['tags']).toLowerCase();
      if (!name.contains(q) && !tags.contains(q)) return false;
    }
    return true;
  }).toList();
}
