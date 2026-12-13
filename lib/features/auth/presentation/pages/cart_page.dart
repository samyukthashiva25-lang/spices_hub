import 'package:flutter/material.dart';

import '/features/common/formatters.dart';
import '/features/common/product_card.dart';
import '/features/common/product_image.dart';
import '/features/common/quantity_dialog.dart';
import '/features/common/session_actions.dart';
import '/services/backend_service.dart';
import '/services/cart_service.dart';
import '/services/session_manager.dart';

enum _PaymentMethod { cod, credit }

extension on _PaymentMethod {
  String get apiValue => this == _PaymentMethod.credit ? 'CREDIT_LIMIT' : 'COD';
}

class CartPage extends StatefulWidget {
  const CartPage({super.key});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final BackendService _backendService = BackendService();
  final CartService _cartService = CartService();
  final TextEditingController _addressController = TextEditingController();
  final GlobalKey<FormState> _addressFormKey = GlobalKey<FormState>();

  bool _isSyncing = true;
  bool _isProcessingCheckout = false;
  _PaymentMethod _paymentMethod = _PaymentMethod.cod;

  @override
  void initState() {
    super.initState();
    _cartService.addListener(_onCartChanged);
    _syncCart();
  }

  @override
  void dispose() {
    _cartService.removeListener(_onCartChanged);
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _syncCart() async {
    await _cartService.fetchCartFromBackend();
    if (mounted) setState(() => _isSyncing = false);
  }

  void _onCartChanged() {
    if (mounted) setState(() {});
  }

  double get _availableCredit =>
      parseAmount(SessionManager.instance.currentUserProfile?['creditlimit']);

  double get _subtotal => _cartService.totalCartAmount;
  double get _tax => computeTax(_subtotal, _cartService.taxRate);
  double get _estimatedTotal => _subtotal + _tax;

  Future<void> _updateQuantity(CartItem item, int quantity) async {
    try {
      await _cartService.updateQuantity(item.uniqueCartKey, quantity.clamp(0, kMaxQuantity));
    } catch (e) {
      if (!mounted || handleSessionExpiry(context, e)) return;
      showAppSnackBar(context, errorMessageOf(e, fallback: 'Could not update the cart.'), isError: true);
    }
  }

  Future<void> _removeItem(CartItem item) async {
    try {
      await _cartService.removeFromCart(item.uniqueCartKey);
    } catch (e) {
      if (!mounted || handleSessionExpiry(context, e)) return;
      showAppSnackBar(context, errorMessageOf(e, fallback: 'Could not remove the item.'), isError: true);
    }
  }

  Future<void> _placeOrder() async {
    if (_isProcessingCheckout || _cartService.items.isEmpty) return;
    FocusScope.of(context).unfocus();
    if (_addressFormKey.currentState?.validate() != true) {
      showAppSnackBar(context, 'Please enter a delivery address.', isError: true);
      return;
    }

    final uid = SessionManager.instance.uid;
    if (uid == null) {
      logoutVendor(context);
      return;
    }

    final method = _paymentMethod;
    if (method == _PaymentMethod.credit && _estimatedTotal > _availableCredit) {
      showAppSnackBar(
        context,
        'Order total exceeds your available credit of ${formatRupees(_availableCredit)}.',
        isError: true,
      );
      return;
    }

    setState(() => _isProcessingCheckout = true);
    try {
      final response = await _backendService.checkout(
        uid,
        shippingAddress: _addressController.text.trim(),
        paymentMethod: method.apiValue,
      );

      // The server has already emptied the cart; only clear local state.
      _cartService.clearLocal();

      final remaining = response['remainingCreditLimit'];
      if (method == _PaymentMethod.credit && remaining != null) {
        applyProfileUpdate({'creditlimit': remaining});
      }

      if (!mounted) return;
      _addressController.clear();
      setState(() => _paymentMethod = _PaymentMethod.cod);
      _showOrderPlacedSheet(response);
    } catch (e) {
      debugPrint('Checkout failed: $e');
      if (!mounted || handleSessionExpiry(context, e)) return;
      showAppSnackBar(
        context,
        errorMessageOf(e, fallback: 'Could not place your order. Please try again.'),
        isError: true,
      );
      // Prices or stock may have changed server-side; resync the cart.
      _cartService.fetchCartFromBackend();
    } finally {
      if (mounted) setState(() => _isProcessingCheckout = false);
    }
  }

  void _showOrderPlacedSheet(Map<String, dynamic> order) {
    final String paymentText =
        asText(order['paymentMethod']) == 'CREDIT_LIMIT' ? 'Credit Limit' : 'Cash on Delivery';
    final double subtotal = parseAmount(order['subtotal']);
    final double tax = parseAmount(order['taxAmount']);
    final double total = parseAmount(order['totalAmount']);
    final dynamic remaining = order['remainingCreditLimit'];

    showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: const BoxDecoration(color: Color(0xFFE6F4EA), shape: BoxShape.circle),
                  child: const Icon(Icons.done_rounded, color: Color(0xFF137333), size: 52),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Order Placed!',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.black),
                ),
                const SizedBox(height: 8),
                Text(
                  "Your order has been placed successfully.\nWe'll notify you when it's confirmed.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 14, height: 1.4),
                ),
                const SizedBox(height: 24),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      _summaryRow('Order ID', asText(order['orderId'], '—'), bold: true),
                      const SizedBox(height: 10),
                      _summaryRow('Payment', paymentText),
                      const SizedBox(height: 10),
                      _summaryRow('Subtotal', formatRupees(subtotal)),
                      const SizedBox(height: 10),
                      _summaryRow('Tax', formatRupees(tax)),
                      const Divider(height: 24, color: Color(0xFFE0E0E0)),
                      _summaryRow('Total', formatRupees(total), bold: true, highlight: true),
                      if (remaining != null) ...[
                        const SizedBox(height: 10),
                        _summaryRow('Remaining credit', formatRupees(parseAmount(remaining))),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kBrandOrange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      Navigator.pushNamed(context, '/order_history');
                    },
                    child: const Text('View My Orders', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    Navigator.popUntil(context, (route) => route.isFirst);
                  },
                  child: const Text('Continue Shopping', style: TextStyle(color: Colors.black87)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false, bool highlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: highlight ? 17 : 14,
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: highlight ? kBrandOrange : Colors.black,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _cartService.items;
    final bool canPop = Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: const Color(0xFFFDFDFD),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        leading: canPop
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black, size: 20),
                tooltip: 'Back',
                onPressed: () => Navigator.pop(context),
              )
            : null,
        titleSpacing: canPop ? 0 : 16,
        title: Row(
          children: [
            const Text(
              'My Cart',
              style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 22),
            ),
            if (items.isNotEmpty && !_isSyncing) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: kBrandOrange, borderRadius: BorderRadius.circular(16)),
                child: Text(
                  '${_cartService.totalItemCount}',
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
      ),
      body: _isSyncing
          ? const Center(child: CircularProgressIndicator(color: kBrandOrange))
          : RefreshIndicator(
              color: kBrandOrange,
              onRefresh: _cartService.fetchCartFromBackend,
              child: items.isEmpty ? _buildEmptyState() : _buildCartBody(items),
            ),
      bottomNavigationBar: !_isSyncing && items.isNotEmpty ? _buildFooter() : null,
    );
  }

  Widget _buildCartBody(List<CartItem> items) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.all(16.0),
      children: [
        for (final item in items) _buildCartItemCard(item),
        const SizedBox(height: 12),
        _buildOrderSummary(),
        const SizedBox(height: 24),
        const Text(
          'Delivery Address',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
        ),
        const SizedBox(height: 12),
        Form(
          key: _addressFormKey,
          child: TextFormField(
            controller: _addressController,
            minLines: 2,
            maxLines: 4,
            maxLength: 300,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: 'Shop address, street, city, PIN code',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFEEEEEE)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFEEEEEE)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: kBrandOrange),
              ),
            ),
            validator: (value) {
              final v = value?.trim() ?? '';
              if (v.isEmpty) return 'Please enter a delivery address';
              if (v.length < 10) return 'Please enter the full delivery address';
              return null;
            },
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Payment Method',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
        ),
        const SizedBox(height: 12),
        _buildPaymentOption(
          method: _PaymentMethod.cod,
          title: 'Cash on Delivery',
          icon: Icons.money_rounded,
          iconColor: Colors.green,
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder<int>(
          valueListenable: profileRevision,
          builder: (context, _, _) {
            final bool sufficient = _estimatedTotal <= _availableCredit;
            return _buildPaymentOption(
              method: _PaymentMethod.credit,
              title: 'Use Credit Limit',
              subtitle: sufficient
                  ? 'Available: ${formatRupees(_availableCredit)}'
                  : 'Insufficient credit (available ${formatRupees(_availableCredit)})',
              icon: Icons.credit_card_rounded,
              iconColor: Colors.blueGrey,
              enabled: sufficient,
            );
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildCartItemCard(CartItem item) {
    final double lineTotal = item.price * item.quantity;

    Widget qtyButton(IconData icon, VoidCallback? onTap, String tooltip) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFEEEEEE)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 16, color: onTap == null ? Colors.grey.shade300 : Colors.black87),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          children: [
            SizedBox(
              width: 80,
              height: 80,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ProductImage(source: item.imagePath, iconSize: 28),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.productName.isEmpty ? 'Product' : item.productName,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.variantWeight} · ${formatRupees(item.price)} each',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      qtyButton(
                        Icons.remove_rounded,
                        _isProcessingCheckout
                            ? null
                            : () => item.quantity > 1
                                ? _updateQuantity(item, item.quantity - 1)
                                : _confirmDelete(item),
                        'Decrease quantity',
                      ),
                      InkWell(
                        onTap: _isProcessingCheckout
                            ? null
                            : () async {
                                final qty = await showQuantityDialog(context, initial: item.quantity);
                                if (qty != null && qty != item.quantity) _updateQuantity(item, qty);
                              },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4),
                          child: Text(
                            '${item.quantity}',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black),
                          ),
                        ),
                      ),
                      qtyButton(
                        Icons.add_rounded,
                        _isProcessingCheckout || item.quantity >= kMaxQuantity
                            ? null
                            : () => _updateQuantity(item, item.quantity + 1),
                        'Increase quantity',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: _isProcessingCheckout ? null : () => _confirmDelete(item),
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 22),
                  tooltip: 'Remove',
                  constraints: const BoxConstraints(),
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(height: 16),
                Text(
                  formatRupees(lineTotal),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kBrandOrange),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(CartItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Item'),
        content: Text('Remove ${item.productName} (${item.variantWeight}) from your cart?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _removeItem(item);
  }

  Widget _buildOrderSummary() {
    final int taxPercent = (_cartService.taxRate * 100).round();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Summary',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
          ),
          const SizedBox(height: 14),
          _summaryRow('Subtotal', formatRupees(_subtotal)),
          const SizedBox(height: 10),
          _summaryRow('Tax ($taxPercent%)', formatRupees(_tax)),
          const Divider(height: 24, color: Color(0xFFEEEEEE)),
          _summaryRow('Estimated Total', formatRupees(_estimatedTotal), bold: true, highlight: true),
          const SizedBox(height: 8),
          Text(
            'Final amount is confirmed when the order is placed.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentOption({
    required _PaymentMethod method,
    required String title,
    String? subtitle,
    required IconData icon,
    required Color iconColor,
    bool enabled = true,
  }) {
    final bool isSelected = _paymentMethod == method && enabled;
    // If credit became insufficient while selected, fall back to COD.
    if (!enabled && _paymentMethod == method) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _paymentMethod == method) setState(() => _paymentMethod = _PaymentMethod.cod);
      });
    }

    return InkWell(
      onTap: enabled && !_isProcessingCheckout ? () => setState(() => _paymentMethod = method) : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFF6EB) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? kBrandOrange : const Color(0xFFEEEEEE),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Row(
            children: [
              Icon(
                isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: kBrandOrange,
                size: 22,
              ),
              const SizedBox(width: 12),
              Icon(icon, color: iconColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected ? kBrandOrange : Colors.black87,
                      ),
                    ),
                    if (subtitle != null)
                      Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 10, offset: const Offset(0, -4)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _isProcessingCheckout ? null : _placeOrder,
            style: ElevatedButton.styleFrom(
              backgroundColor: kBrandOrange,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.orange.shade300,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _isProcessingCheckout
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : Text(
                    'Place Order · ${formatRupees(_estimatedTotal)}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final bool canPop = Navigator.of(context).canPop();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24.0),
      children: [
        const SizedBox(height: 60),
        Icon(Icons.shopping_cart_outlined, size: 70, color: Colors.grey.shade400),
        const SizedBox(height: 24),
        const Text(
          'Your cart is empty',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black),
        ),
        const SizedBox(height: 8),
        Text(
          'Add products from the catalogue\nto place a bulk order',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Colors.grey.shade500, height: 1.4),
        ),
        if (canPop) ...[
          const SizedBox(height: 32),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: () => Navigator.popUntil(context, (route) => route.isFirst),
              style: ElevatedButton.styleFrom(
                backgroundColor: kBrandOrange,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Browse Products', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ],
    );
  }
}
