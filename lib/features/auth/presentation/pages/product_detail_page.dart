import 'package:flutter/material.dart';

import '/features/common/formatters.dart';
import '/features/common/product_card.dart';
import '/features/common/product_image.dart';
import '/features/common/quantity_dialog.dart';
import '/features/common/session_actions.dart';
import '/services/backend_service.dart';
import '/services/wishlist_service.dart';

/// Shows one product. Expects route arguments `{'id': String, 'product': Map?}`;
/// when the product map is missing it is looked up in the catalog by id.
class ProductDetailPage extends StatefulWidget {
  const ProductDetailPage({super.key});

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  final BackendService _backendService = BackendService();

  Map<String, dynamic>? _product;
  List<Map<String, dynamic>> _variants = [];
  int _selectedVariant = 0;
  int _quantity = 1;

  bool _isLoading = true;
  bool _isAdding = false;
  String? _errorMessage;
  bool _didLoad = false;

  String _productId = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didLoad) return;
    _didLoad = true;

    // Read route arguments synchronously; no setState is needed during this first pass.
    final args = ModalRoute.of(context)?.settings.arguments;
    _productId = args is Map ? asText(args['id']) : '';
    final dynamic passed = args is Map ? args['product'] : null;

    if (passed is Map) {
      _setProduct(Map<String, dynamic>.from(passed));
      _isLoading = false;
    } else if (_productId.isEmpty) {
      _errorMessage = 'This product could not be opened.';
      _isLoading = false;
    } else {
      _fetchProduct();
    }
  }

  void _retry() {
    if (_productId.isEmpty) {
      Navigator.maybePop(context);
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    _fetchProduct();
  }

  Future<void> _fetchProduct() async {
    final id = _productId;
    try {
      final catalog = await _backendService.getAllSpices();
      final match = catalog
          .whereType<Map>()
          .map((p) => Map<String, dynamic>.from(p))
          .where((p) => asText(p['id']) == id)
          .firstOrNull;
      if (!mounted) return;
      setState(() {
        if (match == null) {
          _errorMessage = 'This product is no longer available.';
        } else {
          _setProduct(match);
        }
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Product load failed: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = errorMessageOf(e, fallback: 'Could not load this product. Please try again.');
        _isLoading = false;
      });
    }
  }

  void _setProduct(Map<String, dynamic> product) {
    _product = product;
    _variants = parseVariants(product['variant']);
    _selectVariant(0);
  }

  /// Minimum order note configured on the variant (informational; the server
  /// validates the actual order).
  String get _minOrderNote =>
      _variants.isEmpty ? '' : asText(_variants[_selectedVariant]['minOrder']);

  void _selectVariant(int index) {
    _selectedVariant = index;
    _quantity = 1;
  }

  Future<void> _addToCart({bool goToCart = false}) async {
    final product = _product;
    if (product == null || _variants.isEmpty || _isAdding) return;
    setState(() => _isAdding = true);
    final ok = await addProductToCart(
      context,
      product: product,
      variant: _variants[_selectedVariant],
      quantity: _quantity,
    );
    if (!mounted) return;
    setState(() => _isAdding = false);
    if (ok && goToCart) Navigator.pushNamed(context, '/cart');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _isLoading || _errorMessage != null
          ? AppBar(backgroundColor: Colors.white, elevation: 0, foregroundColor: Colors.black)
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: kBrandOrange))
          : _errorMessage != null
              ? ErrorRetryView(message: _errorMessage!, onRetry: _retry)
              : Stack(
                  children: [
                    _buildContent(),
                    _buildTopBar(),
                  ],
                ),
      bottomNavigationBar: _isLoading || _errorMessage != null ? null : _buildFooter(),
    );
  }

  Widget _buildTopBar() {
    final product = _product!;
    final String productId = asText(product['id']);

    return Positioned(
      top: MediaQuery.of(context).padding.top + 10,
      left: 16,
      right: 16,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          CircleAvatar(
            backgroundColor: Colors.white.withValues(alpha: 0.9),
            radius: 20,
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.black, size: 20),
              tooltip: 'Back',
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
          ValueListenableBuilder<List<Map<String, dynamic>>>(
            valueListenable: WishlistService.instance,
            builder: (context, wishlist, _) {
              final bool isFav = wishlist.any((e) => e['id'] == productId);
              return CircleAvatar(
                backgroundColor: Colors.white.withValues(alpha: 0.9),
                radius: 20,
                child: IconButton(
                  tooltip: isFav ? 'Remove from wishlist' : 'Add to wishlist',
                  icon: Icon(
                    isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: isFav ? kBrandOrange : Colors.black54,
                    size: 20,
                  ),
                  onPressed: () => toggleWishlist(context, product),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final product = _product!;
    final String name = asText(product['productname'], 'Unnamed product');
    final String category = asText(product['category']);
    final String description = asText(product['description']);
    final double unitPrice = _variants.isEmpty ? 0 : parseAmount(_variants[_selectedVariant]['price']);
    final double total = unitPrice * _quantity;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.40,
            width: double.infinity,
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(32),
                bottomRight: Radius.circular(32),
              ),
              child: ProductImage(source: asText(product['images']), iconSize: 80),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 26, color: Colors.black, letterSpacing: -0.5),
                ),
                if (category.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(category, style: const TextStyle(color: Colors.grey, fontSize: 15)),
                ],
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(description, style: TextStyle(color: Colors.grey.shade700, fontSize: 14, height: 1.4)),
                ],
                const SizedBox(height: 24),
                const Text(
                  'Select Variant',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
                ),
                const SizedBox(height: 12),
                if (_variants.isEmpty)
                  Text(
                    'This product has no purchasable variants right now.',
                    style: TextStyle(color: Colors.grey.shade600),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (int i = 0; i < _variants.length; i++) _buildVariantChip(i),
                    ],
                  ),
                if (_variants.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Text(
                        'Quantity',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
                      ),
                      if (_minOrderNote.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text('(min. order: $_minOrderNote)', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildQuantityStepper(),
                  const SizedBox(height: 28),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF6EB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total (excl. tax):',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Colors.black),
                        ),
                        Flexible(
                          child: Text(
                            formatRupees(total),
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kBrandOrange),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVariantChip(int index) {
    final variant = _variants[index];
    final bool isSelected = index == _selectedVariant;
    final double price = parseAmount(variant['price']);

    return GestureDetector(
      onTap: () => setState(() => _selectVariant(index)),
      child: Container(
        constraints: const BoxConstraints(minWidth: 100),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFF6EB) : const Color(0xFFF7F7F7),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? kBrandOrange : Colors.transparent, width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              variantLabel(variant),
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? kBrandOrange : Colors.black87,
              ),
            ),
            if (price > 0) ...[
              const SizedBox(height: 4),
              Text(
                formatRupees(price),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? kBrandOrange : Colors.grey.shade600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuantityStepper() {
    final bool canDecrement = _quantity > 1;
    final bool canIncrement = _quantity < kMaxQuantity;

    Widget stepButton({required IconData icon, required bool enabled, required VoidCallback onTap, required bool primary}) {
      return Material(
        color: enabled ? (primary ? kBrandOrange : const Color(0xFFF7F7F7)) : const Color(0xFFEFEFEF),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 48,
            height: 44,
            child: Icon(icon, size: 18, color: primary && enabled ? Colors.white : Colors.black),
          ),
        ),
      );
    }

    return Row(
      children: [
        stepButton(
          icon: Icons.remove,
          enabled: canDecrement,
          primary: false,
          onTap: () => setState(() => _quantity--),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            final qty = await showQuantityDialog(context, initial: _quantity);
            if (qty != null && mounted) setState(() => _quantity = qty);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10),
            child: Text(
              '$_quantity',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black),
            ),
          ),
        ),
        stepButton(
          icon: Icons.add,
          enabled: canIncrement,
          primary: true,
          onTap: () => setState(() => _quantity++),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final bool disabled = _variants.isEmpty || _isAdding;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade100, width: 1)),
        ),
        child: Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: disabled ? null : () => _addToCart(goToCart: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF7F7F7),
                  foregroundColor: Colors.black,
                  elevation: 0,
                  minimumSize: const Size(0, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Buy Now', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: ElevatedButton(
                onPressed: disabled ? null : () => _addToCart(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kBrandOrange,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.orange.shade200,
                  elevation: 0,
                  minimumSize: const Size(0, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isAdding
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : const Text('Add to Cart', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
