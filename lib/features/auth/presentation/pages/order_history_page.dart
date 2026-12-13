import 'package:flutter/material.dart';

import '/features/common/formatters.dart';
import '/features/common/product_card.dart';
import '/features/common/session_actions.dart';
import '/services/backend_service.dart';
import '/services/session_manager.dart';

class OrderHistoryPage extends StatefulWidget {
  const OrderHistoryPage({super.key});

  @override
  State<OrderHistoryPage> createState() => _OrderHistoryPageState();
}

class _OrderHistoryPageState extends State<OrderHistoryPage> {
  final BackendService _backendService = BackendService();
  
  bool _isLoading = true;
  String? _errorMessage;
  String _selectedFilter = "All";
  List<Map<String, dynamic>> _allOrders = [];
  List<Map<String, dynamic>> _filteredOrders = [];

  final List<String> _filters = ["All", "Pending", "Confirmed", "Delivered", "Cancelled"];

  @override
  void initState() {
    super.initState();
    _fetchOrderHistory();
  }

  Future<void> _fetchOrderHistory() async {
    final uid = SessionManager.instance.uid;
    if (uid == null) {
      setState(() {
        _errorMessage = 'Your session has ended. Please log in again.';
        _isLoading = false;
      });
      return;
    }

    try {
      final data = await _backendService.getUserOrderHistory(uid);
      final orders = data.whereType<Map>().map((o) => Map<String, dynamic>.from(o)).toList();
      // Newest first; orders without a parseable date go last.
      orders.sort((a, b) {
        final da = parseOrderDate(a['date']);
        final db = parseOrderDate(b['date']);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });
      if (!mounted) return;
      setState(() {
        _allOrders = orders;
        _applyFilter();
        _errorMessage = null;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Order history load failed: $e");
      if (!mounted || handleSessionExpiry(context, e)) return;
      setState(() {
        _errorMessage = errorMessageOf(e, fallback: 'Could not load your orders. Please try again.');
        _isLoading = false;
      });
    }
  }

  void _retry() {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    _fetchOrderHistory();
  }

  String _statusOf(Map<String, dynamic> order) => asText(order['status'], 'Pending');

  void _applyFilter() {
    if (_selectedFilter == "All") {
      _filteredOrders = _allOrders;
    } else {
      _filteredOrders = _allOrders
          .where((order) => _statusOf(order).toLowerCase() == _selectedFilter.toLowerCase())
          .toList();
    }
  }

  void _onFilterSelected(String filter) {
    setState(() {
      _selectedFilter = filter;
      _applyFilter();
    });
  }

  Color _getStatusTextColor(String status) {
    switch (status.toLowerCase()) {
      case 'confirmed': return const Color(0xFF137333);
      case 'delivered': return const Color(0xFF1A73E8);
      case 'cancelled':
      case 'rejected': return const Color(0xFFC5221F);
      default: return const Color(0xFFB06000);
    }
  }

  Color _getStatusBgColor(String status) {
    switch (status.toLowerCase()) {
      case 'confirmed': return const Color(0xFFE6F4EA);
      case 'delivered': return const Color(0xFFE8F0FE);
      case 'cancelled':
      case 'rejected': return const Color(0xFFFCE8E6);
      default: return const Color(0xFFFEF7E0);
    }
  }

  void _openOrderDetailsPopup(Map<String, dynamic> order) {
    final double grandTotal = parseAmount(order['amount'] ?? order['totalAmount']);
    final bool hasBreakdown = order['subtotal'] != null;
    final double subtotal = parseAmount(order['subtotal']);
    final double taxAmount = parseAmount(order['taxAmount']);
    final List<Map<String, dynamic>> orderItems = (order['items'] is List ? order['items'] as List : const [])
        .whereType<Map>()
        .map((i) => Map<String, dynamic>.from(i))
        .toList();
    final String status = _statusOf(order);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (BuildContext context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                        asText(order['orderId'], 'Order'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _getStatusBgColor(status),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: _getStatusTextColor(status),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
  "Placed on ${formatOrderDate(order['date'])}",
  style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16.0),
                    child: Divider(color: Color(0xFFEEEEEE)),
                  ),
                  
                  const Text("Items Ordered", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  
                  orderItems.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8.0),
                          child: Text("No product details found for this order record.", style: TextStyle(color: Colors.grey, fontSize: 13)),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: orderItems.length,
                          itemBuilder: (context, itemIndex) {
                            final item = orderItems[itemIndex];
                            final int itemQty = parseInt(item['quantity'], fallback: 1);
                            final double unitPrice = parseAmount(item['priceperunit']);
                            final double lineTotal = item['subtotal'] != null
                                ? parseAmount(item['subtotal'])
                                : unitPrice * itemQty;
                            
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFEEEEEE)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          asText(item['productname'], 'Product'),
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          "${asText(item['selectedweight'])}  ×  $itemQty${unitPrice > 0 ? '  @ ${formatRupees(unitPrice)}' : ''}",
                                          style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    formatRupees(lineTotal),
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF99417)),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        
                  const SizedBox(height: 16),
                  const Text("Delivery Information", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFEEEEEE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Shipping Address", style: TextStyle(fontSize: 13, color: Colors.grey)),
                        const SizedBox(height: 4),
                        Text(
                          asText(order['shippingAddress'], 'Not provided'),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.3),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12.0),
                          child: Divider(color: Color(0xFFEEEEEE)),
                        ),
                        const Text("Payment Method", style: TextStyle(fontSize: 13, color: Colors.grey)),
                        const SizedBox(height: 4),
                        Text(
                          asText(order['paymentMethod']) == "CREDIT_LIMIT" ? "Credit Limit" : "Cash on Delivery (COD)",
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8F9FA),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        if (hasBreakdown) ...[
                          _buildInvoiceRow("Subtotal", formatRupees(subtotal)),
                          const SizedBox(height: 10),
                          _buildInvoiceRow("Tax", formatRupees(taxAmount)),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12.0),
                            child: Divider(color: Color(0xFFE0E0E0)),
                          ),
                        ],
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text("Order Total", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            Text(
                              formatRupees(grandTotal),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFFF99417)),
                            ),
                          ],
                        )
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildInvoiceRow(String field, String val) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(field, style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
        Text(
          val,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.black87,
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDFDFD),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Colors.black,
        title: const Text(
          "Order History",
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 22),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFF99417)))
          : _errorMessage != null
          ? ErrorRetryView(message: _errorMessage!, onRetry: _retry)
          : RefreshIndicator(
              color: const Color(0xFFF99417),
              onRefresh: _fetchOrderHistory,
              child: Column(
                children: [
                  SizedBox(
                    height: 56,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      itemCount: _filters.length,
                      itemBuilder: (context, index) {
                        final filter = _filters[index];
                        final isSelected = _selectedFilter == filter;
                        return GestureDetector(
                          onTap: () => _onFilterSelected(filter),
                          child: Container(
                            margin: const EdgeInsets.only(right: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFFF99417) : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected ? const Color(0xFFF99417) : const Color(0xFFE0E0E0),
                                width: 1,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                filter,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? Colors.white : Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: _filteredOrders.isEmpty
                        ? _buildEmptyState()
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            itemCount: _filteredOrders.length,
                            itemBuilder: (context, index) {
                              final order = _filteredOrders[index];
                              return _buildOrderHistoryCard(order);
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildOrderHistoryCard(Map<String, dynamic> order) {
    final String status = _statusOf(order);
    final String orderId = asText(order['orderId'], 'Order');
    final int itemsCount = order['itemCount'] != null
        ? parseInt(order['itemCount'])
        : (order['items'] is List ? (order['items'] as List).length : 0);

    return GestureDetector(
      onTap: () => _openOrderDetailsPopup(order),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      orderId,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatusBgColor(status),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: _getStatusTextColor(status),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              
Text(
  formatOrderDate(order['date']),
  style: TextStyle(fontSize: 13, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14.0),
                child: Divider(color: Color(0xFFEEEEEE), height: 1),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        "$itemsCount ${itemsCount == 1 ? 'item' : 'items'}",
                        style: TextStyle(fontSize: 14, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(width: 16),
                      TextButton(
                        onPressed: () => _openOrderDetailsPopup(order),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Row(
                          children: [
                            Text(
                              "View Details",
                              style: TextStyle(color: Color(0xFFF99417), fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                            SizedBox(width: 4),
                            Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFFF99417)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Text(
                    formatRupees(parseAmount(order['amount'] ?? order['totalAmount'])),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF99417)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.6,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.assignment_outlined, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              _selectedFilter == "All" ? "You haven't placed any orders yet" : "No $_selectedFilter orders found",
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ],
        ),
      ),
    );
  }
}
