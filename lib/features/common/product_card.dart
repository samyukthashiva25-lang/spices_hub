import 'package:flutter/material.dart';

import '/services/cart_service.dart';
import '/services/wishlist_service.dart';
import 'formatters.dart';
import 'product_image.dart';
import 'session_actions.dart';

const Color kBrandOrange = Color(0xFFF99417);

/// Grid layout shared by the home and catalog screens.
const SliverGridDelegate kProductGridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 240,
  mainAxisExtent: 290,
  crossAxisSpacing: 8,
  mainAxisSpacing: 8,
);

/// Opens the product detail screen, passing the product so it need not be refetched.
void openProductDetail(BuildContext context, Map<String, dynamic> product) {
  final id = asText(product['id']);
  if (id.isEmpty) return;
  Navigator.pushNamed(
    context,
    '/product_detail_page',
    arguments: {'id': id, 'product': product},
  );
}

/// Adds or removes a product from the wishlist.
void toggleWishlist(BuildContext context, Map<String, dynamic> product) {
  final id = asText(product['id']);
  if (id.isEmpty) return;
  final name = asText(product['productname'], 'Product');
  final wishlist = WishlistService.instance;

  if (wishlist.items.any((item) => item['id'] == id)) {
    wishlist.removeFromWishlist(id);
    showAppSnackBar(context, '$name removed from wishlist');
    return;
  }

  final variants = parseVariants(product['variant']);
  final price = lowestPrice(variants);
  wishlist.addToWishlist(
    {
      'id': id,
      'productname': name,
      if (price != null) 'price': formatRupees(price),
      'images': asText(product['images']),
    },
    variants.map((v) => asText(v['weight'])).where((w) => w.isNotEmpty).toSet().join(', '),
  );
  showAppSnackBar(context, '$name added to wishlist');
}

/// Adds [quantity] of [variant] to the server cart. Returns true on success and
/// shows the server's message on failure.
Future<bool> addProductToCart(
  BuildContext context, {
  required Map<String, dynamic> product,
  required Map<String, dynamic> variant,
  required int quantity,
}) async {
  final name = asText(product['productname'], 'Product');
  try {
    await CartService().addToCart(
      productId: asText(product['id']),
      productName: name,
      imagePath: asText(product['images']).isEmpty ? null : asText(product['images']),
      variant: variant,
      quantity: quantity,
    );
    if (context.mounted) showAppSnackBar(context, '$name (${asText(variant['weight'])}) added to cart');
    return true;
  } catch (e) {
    debugPrint('Add to cart failed: $e');
    if (context.mounted && !handleSessionExpiry(context, e)) {
      showAppSnackBar(
        context,
        errorMessageOf(e, fallback: 'Could not add $name to cart. Please try again.'),
        isError: true,
      );
    }
    return false;
  }
}

class ProductCard extends StatefulWidget {
  final Map<String, dynamic> product;

  const ProductCard({super.key, required this.product});

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _adding = false;

  Future<void> _quickAdd(Map<String, dynamic> variant) async {
    setState(() => _adding = true);
    await addProductToCart(context, product: widget.product, variant: variant, quantity: 1);
    if (mounted) setState(() => _adding = false);
  }

  String? _badge(dynamic tags) {
    final text = asText(tags);
    if (text.isEmpty || text.contains('{') || text.contains('[')) return null;
    return text.length > 18 ? '${text.substring(0, 18)}…' : text;
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final id = asText(product['id']);
    final name = asText(product['productname'], 'Unnamed product');
    final variants = parseVariants(product['variant']);
    final weights = variants.map((v) => asText(v['weight'])).toSet().join(', ');
    final price = lowestPrice(variants);
    final badge = _badge(product['tags']);
    final Map<String, dynamic>? defaultVariant = variants.isEmpty ? null : variants.first;

    return GestureDetector(
      onTap: () => openProductDetail(context, product),
      child: Card(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: Color(0xFFEEEEEE), width: 1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                      child: ProductImage(source: asText(product['images'])),
                    ),
                  ),
                  if (badge != null)
                    Positioned(
                      top: 0,
                      left: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: const BoxDecoration(
                          color: Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(16),
                            bottomRight: Radius.circular(8),
                          ),
                        ),
                        child: Text(
                          badge,
                          style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: ValueListenableBuilder<List<Map<String, dynamic>>>(
                      valueListenable: WishlistService.instance,
                      builder: (context, items, _) {
                        final isFavorite = items.any((item) => item['id'] == id);
                        return Material(
                          color: Colors.white,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => toggleWishlist(context, product),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                color: isFavorite ? const Color(0xFFE57373) : Colors.grey,
                                size: 20,
                                semanticLabel: isFavorite ? 'Remove from wishlist' : 'Add to wishlist',
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    weights.isEmpty ? 'No variants available' : weights,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    price == null ? '' : 'From ${formatRupees(price)}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kBrandOrange),
                    maxLines: 1,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: ElevatedButton(
                      onPressed: (_adding || defaultVariant == null) ? null : () => _quickAdd(defaultVariant),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kBrandOrange,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.orange.shade200,
                        elevation: 0,
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: _adding
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              defaultVariant == null
                                  ? 'Unavailable'
                                  : variants.length > 1
                                      ? 'Add ${asText(defaultVariant['weight'])}'
                                      : 'Add to Cart',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Error view with a retry button used by list screens.
class ErrorRetryView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorRetryView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 50, color: Colors.grey),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 14)),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(backgroundColor: kBrandOrange),
              child: const Text('Retry', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
