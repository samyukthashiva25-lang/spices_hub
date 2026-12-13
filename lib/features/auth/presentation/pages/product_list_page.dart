import 'package:flutter/material.dart';

import '/features/common/formatters.dart';
import '/features/common/product_card.dart';
import '/features/common/session_actions.dart';
import '/services/backend_service.dart';

class ProductListPage extends StatefulWidget {
  const ProductListPage({super.key});

  @override
  State<ProductListPage> createState() => _ProductListPageState();
}

class _ProductListPageState extends State<ProductListPage> {
  final BackendService _backendService = BackendService();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _allProducts = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  String _selectedCategory = '';

  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchCatalog() async {
    try {
      final data = await _backendService.getAllSpices();
      if (!mounted) return;
      setState(() {
        _allProducts = publishedProducts(data);
        _filteredProducts = _filter();
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      debugPrint('Catalog load failed: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = errorMessageOf(e, fallback: 'Could not load products. Please try again.');
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> _filter() => filterProducts(
        _allProducts,
        category: _selectedCategory,
        query: _searchController.text,
      );

  void _applyFilters() => setState(() => _filteredProducts = _filter());

  void _selectCategory(String name) {
    _selectedCategory = _selectedCategory == name ? '' : name;
    _applyFilters();
  }

  void _retry() {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    _fetchCatalog();
  }

  @override
  Widget build(BuildContext context) {
    final bool canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        leading: canPop
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.black, size: 26),
                tooltip: 'Back',
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: const Text(
          'All Products',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 20),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: kBrandOrange))
          : _errorMessage != null
              ? ErrorRetryView(message: _errorMessage!, onRetry: _retry)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSearchBar(),
                    _buildCategoryFilterBar(),
                    const SizedBox(height: 8),
                    Expanded(
                      child: RefreshIndicator(
                        color: kBrandOrange,
                        onRefresh: _fetchCatalog,
                        child: _buildProductGrid(),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: TextField(
        controller: _searchController,
        onChanged: (_) => _applyFilters(),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search products in catalog...',
          prefixIcon: const Icon(Icons.search_outlined, color: Colors.grey, size: 22),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, color: Colors.grey),
                  tooltip: 'Clear search',
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    _searchController.clear();
                    _applyFilters();
                  },
                )
              : null,
          hintStyle: const TextStyle(color: Colors.grey, fontSize: 15),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
      ),
    );
  }

  Widget _buildCategoryFilterBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 44,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: kProductCategories.length,
            itemBuilder: (context, index) {
              final (label, emoji) = kProductCategories[index];
              final isSelected = _selectedCategory == label;
              return GestureDetector(
                onTap: () => _selectCategory(label),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFFFFF0E0) : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected ? kBrandOrange : const Color(0xFFEEEEEE),
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(emoji, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          color: isSelected ? kBrandOrange : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (_selectedCategory.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 8),
            child: Row(
              children: [
                Text(
                  "Showing: $_selectedCategory",
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () => _selectCategory(_selectedCategory),
                  child: const Text(
                    '(Clear)',
                    style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildProductGrid() {
    if (_filteredProducts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(60),
        children: const [
          Icon(Icons.search_off_rounded, size: 60, color: Colors.grey),
          SizedBox(height: 12),
          Text(
            'No products match.',
            style: TextStyle(color: Colors.grey, fontSize: 15, fontWeight: FontWeight.w500),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: _filteredProducts.length,
      gridDelegate: kProductGridDelegate,
      itemBuilder: (context, index) {
        final product = _filteredProducts[index];
        return ProductCard(key: ValueKey(asText(product['id'], '$index')), product: product);
      },
    );
  }
}
