import 'package:flutter/material.dart';

import '/features/common/formatters.dart';
import '/features/common/product_card.dart';
import '/features/common/session_actions.dart';
import '/services/backend_service.dart';
import '/services/session_manager.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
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
    _loadDashboard();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    // Refresh the profile in parallel so the credit balance is current.
    final profileFuture = refreshVendorProfile();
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
      debugPrint('Home catalog load failed: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = errorMessageOf(e, fallback: 'Could not load products. Please try again.');
        _isLoading = false;
      });
    }
    await profileFuture;
  }

  List<Map<String, dynamic>> _filter() => filterProducts(
        _allProducts,
        category: _selectedCategory,
        query: _searchController.text,
      );

  void _applyFilters() {
    setState(() => _filteredProducts = _filter());
  }

  void _selectCategory(String name) {
    _selectedCategory = _selectedCategory == name ? '' : name;
    _applyFilters();
  }

  void _retry() {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    _loadDashboard();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: ValueListenableBuilder<int>(
          valueListenable: profileRevision,
          builder: (context, _, _) => Text(
            asText(SessionManager.instance.currentUserProfile?['shopname'], 'SpicesHub'),
            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 22),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: kBrandOrange))
          : _errorMessage != null
              ? ErrorRetryView(message: _errorMessage!, onRetry: _retry)
              : RefreshIndicator(
                  color: kBrandOrange,
                  onRefresh: _loadDashboard,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildCreditBar(),
                            const SizedBox(height: 8),
                            _buildSearchBar(),
                            _buildBanner(),
                            _buildCategorySection(),
                            const SizedBox(height: 16),
                            _buildProductGridHeader(),
                          ],
                        ),
                      ),
                      if (_filteredProducts.isEmpty)
                        const SliverToBoxAdapter(child: _EmptyProducts())
                      else
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          sliver: SliverGrid(
                            gridDelegate: kProductGridDelegate,
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => ProductCard(
                                key: ValueKey(asText(_filteredProducts[index]['id'], '$index')),
                                product: _filteredProducts[index],
                              ),
                              childCount: _filteredProducts.length,
                            ),
                          ),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    ],
                  ),
                ),
    );
  }

  Widget _buildCreditBar() {
    return ValueListenableBuilder<int>(
      valueListenable: profileRevision,
      builder: (context, _, _) {
        final credit = parseAmount(SessionManager.instance.currentUserProfile?['creditlimit']);
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
          color: const Color(0xFFFFF0E0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.credit_card_rounded, color: Colors.black87, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Available Credit',
                    style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15, color: Colors.black87),
                  ),
                ],
              ),
              Text(
                formatRupees(credit),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kBrandOrange),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: TextField(
        controller: _searchController,
        onChanged: (_) => _applyFilters(),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search for products...',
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

  Widget _buildBanner() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF221F1F),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Wholesale spices, delivered',
            style: TextStyle(fontSize: 20, color: Colors.white, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 6),
          Text(
            'Order in bulk and pay cash on delivery or with your business credit.',
            style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildCategorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Categories',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black),
              ),
              if (_selectedCategory.isNotEmpty)
                TextButton(
                  onPressed: () => _selectCategory(_selectedCategory),
                  child: const Text('Clear Filter', style: TextStyle(color: Colors.redAccent, fontSize: 13)),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 95,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: kProductCategories.length,
            itemBuilder: (context, index) {
              final (name, emoji) = kProductCategories[index];
              return _buildCategoryCard(emoji, name);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryCard(String emoji, String label) {
    final isSelected = _selectedCategory == label;
    return GestureDetector(
      onTap: () => _selectCategory(label),
      child: Container(
        width: 95,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFF0E0) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? kBrandOrange : const Color(0xFFEEEEEE),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 26)),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? kBrandOrange : Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductGridHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Products',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black),
          ),
          TextButton(
            onPressed: () => Navigator.pushNamed(context, '/product_list'),
            child: const Text(
              'See all',
              style: TextStyle(color: kBrandOrange, fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyProducts extends StatelessWidget {
  const _EmptyProducts();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(40),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 60, color: Colors.grey),
          SizedBox(height: 12),
          Text(
            'No products match.',
            style: TextStyle(color: Colors.grey, fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
