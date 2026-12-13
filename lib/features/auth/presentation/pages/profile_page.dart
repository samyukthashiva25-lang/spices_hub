import 'package:flutter/material.dart';

import '/features/common/formatters.dart';
import '/features/common/session_actions.dart';
import '/services/session_manager.dart';
import '/services/wishlist_service.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again to place orders.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Log out',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) logoutVendor(context);
  }

  /// Helper to generate initials from the shop name (e.g., "Sri Aravind Stores" -> "SA")
  String _getInitials(String shopName) {
    final parts = shopName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return "SH";
    String initials = parts[0][0];
    if (parts.length > 1) initials += parts[1][0];
    return initials.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: profileRevision,
      builder: (context, _, _) => _buildProfile(context),
    );
  }

  Widget _buildProfile(BuildContext context) {
    final profile = SessionManager.instance.currentUserProfile;

    final String shopName = asText(profile?['shopname'], 'Your shop');
    final String ownerName = asText(profile?['ownername'], '—');
    final String phoneNumber = asText(profile?['phonenumber'], '—');
    final String emailId = asText(profile?['emailid'], 'Not provided');
    final String gstRaw = asText(profile?['gstnumber']);
    final String gstNumber = gstRaw.isEmpty || gstRaw == 'PENDING_VERIFICATION'
        ? 'Not provided'
        : gstRaw;
    final String status = asText(profile?['status']).toUpperCase();
    final bool isApproved = status == 'APPROVED';
    final String formattedCredit = formatRupees(
      parseAmount(profile?['creditlimit']),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF9F9F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: const Text(
          "Account",
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 24,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.logout_rounded,
              color: Color(0xFF78828A),
              size: 24,
            ),
            tooltip: 'Log out',
            onPressed: () => _confirmLogout(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        color: const Color(0xFFF99417),
        onRefresh: refreshVendorProfile,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
          child: Column(
            children: [
              // 1. Profile Overview Header Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEFEFEF), width: 1),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: const Color(0xFFF99417),
                      child: Text(
                        _getInitials(shopName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shopName,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ownerName,
                            style: const TextStyle(
                              fontSize: 15,
                              color: Color(0xFF96A0A5),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isApproved
                                  ? const Color(0xFFE8F8F0)
                                  : const Color(0xFFFEF7E0),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isApproved
                                      ? Icons.check
                                      : Icons.hourglass_bottom_rounded,
                                  color: isApproved
                                      ? const Color(0xFF2ECC71)
                                      : const Color(0xFFB06000),
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isApproved
                                      ? "Verified"
                                      : (status.isEmpty
                                            ? "Unverified"
                                            : status),
                                  style: TextStyle(
                                    color: isApproved
                                        ? const Color(0xFF2ECC71)
                                        : const Color(0xFFB06000),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. Business Credit Balance Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(
                    0xFFFFF4E4,
                  ), // Tinted cream accent background
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.credit_card_rounded,
                        color: Color(0xFFF99417),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Available Credit",
                          style: TextStyle(
                            color: Color(0xFF6A7074),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formattedCredit,
                          style: const TextStyle(
                            color: Color(0xFFF99417),
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 3. Shop Information Nested Grid Table Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEFEFEF), width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Shop Information",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildMetaTableRow(
                      Icons.phone_android_outlined,
                      "Mobile",
                      phoneNumber,
                    ),
                    const Divider(color: Color(0xFFF1F1F1), height: 1),
                    _buildMetaTableRow(Icons.email_outlined, "Email", emailId),
                    const Divider(color: Color(0xFFF1F1F1), height: 1),
                    _buildMetaTableRow(
                      Icons.account_balance_rounded,
                      "GST",
                      gstNumber,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Standalone Modular Navigation Cards List Loop
              _buildActionMenuCard(
                icon: Icons.inventory_2_outlined,
                title: "Order History",
                onTap: () => Navigator.pushNamed(context, '/order_history'),
              ),

              // Connected directly with the Wishlist listener component state parameters
              ValueListenableBuilder<List<Map<String, dynamic>>>(
                valueListenable: WishlistService.instance,
                builder: (context, wishlistItems, child) {
                  return _buildActionMenuCard(
                    icon: Icons.favorite_border_rounded,
                    title: "Wishlist",
                    badgeText: "${wishlistItems.length} saved",
                    onTap: () => Navigator.pushNamed(context, '/wishlist'),
                  );
                },
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetaTableRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF78828A)),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF96A0A5),
              fontSize: 14,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionMenuCard({
    required IconData icon,
    required String title,
    String? badgeText,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEFEFEF), width: 1),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        onTap: onTap,
        leading: Icon(icon, color: const Color(0xFF2D3134), size: 22),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            color: Colors.black,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badgeText != null)
              Padding(
                padding: const EdgeInsets.only(right: 6.0),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Color(0xFFF99417),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              color: Color(0xFFB0B9BE),
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}
