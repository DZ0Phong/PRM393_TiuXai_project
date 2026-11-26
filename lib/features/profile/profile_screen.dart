import 'package:tai_xiu_realtime/core/backend_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;

import '../../core/app_text.dart';
import '../../core/currency_format.dart';
import 'package:flutter/services.dart';

import 'change_password_screen.dart';
import 'edit_profile_screen.dart';
import 'account_settings_screen.dart';
import 'about_app_screen.dart';
import 'app_settings_screen.dart';
import 'terms_of_use_screen.dart';
import 'privacy_policy_screen.dart';
import '../leaderboard/leaderboard_screen.dart';
import 'point_activity_screen.dart';

class ProfileScreen extends StatefulWidget {
  final User user;
  final bool isAdmin;

  const ProfileScreen({super.key, required this.user, required this.isAdmin});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isBalanceVisible = true;
  bool _copied = false;
  final _functions = FirebaseFunctions.instanceFor(region: 'asia-southeast1');
  late final _profileStream = FirebaseFirestore.instance
      .doc('users/${widget.user.uid}')
      .snapshots();

  void _copyUserId() {
    final shortId = widget.user.uid.length > 8
        ? widget.user.uid.substring(0, 8).toUpperCase()
        : widget.user.uid.toUpperCase();
    Clipboard.setData(ClipboardData(text: widget.user.uid));
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xff1d2026),
        content: Text(
          'Đã sao chép ID #$shortId vào bộ nhớ tạm',
          style: const TextStyle(color: Color(0xffffc174)),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _showInfoDialog(String title, String content) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff1d2026),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xffffc174), width: 1),
        ),
        title: Row(
          children: [
            const Icon(Icons.stars, color: Color(0xffffc174), size: 24),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                color: Color(0xffffc174),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          content,
          style: const TextStyle(
            color: Color(0xffe1e2eb),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xfff59e0b),
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Đóng',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showLeaderboardSheet() {
    final ranking = _functions.gameCallable('getLeaderboard').call();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xff191c22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: Color(0x33ffc174)),
      ),
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 560),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(Icons.leaderboard, color: Color(0xffffc174), size: 22),
                    SizedBox(width: 8),
                    Text(
                      'Bảng xếp hạng điểm mô phỏng',
                      style: TextStyle(
                        color: Color(0xffffc174),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Điểm mô phỏng PRM393 • Không có giá trị quy đổi',
                  style: TextStyle(color: Color(0xffa08e7a), fontSize: 12),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: FutureBuilder<HttpsCallableResult<dynamic>>(
                    future: ranking,
                    builder: (context, result) {
                      if (result.hasError) {
                        return Center(
                          child: Text(
                            'Lỗi tải: ${result.error}',
                            style: const TextStyle(color: Color(0xffffb4ab)),
                          ),
                        );
                      }
                      if (!result.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: Color(0xffffc174),
                          ),
                        );
                      }
                      final rows = result.data!.data;
                      if (rows is! List || rows.isEmpty) {
                        return const Center(
                          child: Text(
                            'Chưa có người chơi.',
                            style: TextStyle(color: Color(0xffe1e2eb)),
                          ),
                        );
                      }
                      return ListView(
                        shrinkWrap: true,
                        children: [
                          for (final row in rows.whereType<Map>())
                            Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xff272a31),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: row['rank'] == 1
                                      ? const Color(0xffffc174)
                                      : const Color(0x1affffff),
                                ),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: row['rank'] == 1
                                        ? const Color(0xffffc174)
                                        : (row['rank'] == 2
                                              ? const Color(0xffe1e2eb)
                                              : const Color(0xff32353c)),
                                    child: Text(
                                      '#${row['rank'] ?? '—'}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: row['rank'] <= 2
                                            ? Colors.black
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      '${row['nickname'] ?? 'Người chơi'}',
                                      style: const TextStyle(
                                        color: Color(0xffe1e2eb),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${row['balance'] is num ? formatCurrencyAmount((row['balance'] as num).toInt()) : '—'} VNĐ',
                                    style: const TextStyle(
                                      color: Color(0xffffc174),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(this.context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            LeaderboardScreen(functions: _functions),
                      ),
                    );
                  },
                  icon: const Icon(Icons.open_in_full),
                  label: const Text('Mở bảng xếp hạng đầy đủ'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shortUid = widget.user.uid.length > 8
        ? widget.user.uid.substring(0, 8).toUpperCase()
        : widget.user.uid.toUpperCase();

    return Scaffold(
      backgroundColor: const Color(0xff10131a),
      body: Stack(
        children: [
          // Quầng sáng nền hổ phách sang trọng
          Positioned(
            top: -50,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 360,
                height: 240,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x24f59e0b), Color(0x0010131a)],
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // 1. Top Header Bar
                _buildTopBar(),

                // 2. Scrollable Body
                Expanded(
                  child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: _profileStream,
                    builder: (context, userSnap) {
                      if (userSnap.hasError) {
                        return const Center(
                          child: Text(
                            'Không tải được hồ sơ.',
                            style: TextStyle(color: Color(0xffffb4ab)),
                          ),
                        );
                      }
                      if (!userSnap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final userData = userSnap.data?.data();
                      if (userData == null) {
                        return const Center(
                          child: Text(
                            'Hồ sơ chưa sẵn sàng. Hãy thử vào lại.',
                            style: TextStyle(color: Color(0xffffb4ab)),
                          ),
                        );
                      }
                      final balance = userData['balance'] ?? 0;
                      final nickname = userData['nickname'];
                      final isBlocked = userData['blocked'] == true;
                      final preferences = userData['preferences'];
                      final hideBalance =
                          preferences is! Map ||
                          preferences['hideBalance'] != false;

                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: ListView(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            children: [
                              _buildProfileHeroCard(
                                shortUid,
                                isBlocked,
                                nickname: nickname is String ? nickname : null,
                              ),
                              const SizedBox(height: 14),
                              _buildWalletCard(
                                balance,
                                forceHidden: hideBalance,
                              ),
                              const SizedBox(height: 14),
                              _buildOperationalShortcuts(),
                              const SizedBox(height: 14),
                              _buildSettingsMenu(),
                              const SizedBox(height: 16),
                              _buildLogoutButton(),
                              const SizedBox(height: 16),
                              _buildAppFooter(),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xff0b0e14).withValues(alpha: 0.8),
        border: const Border(bottom: BorderSide(color: Color(0x1affffff))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new,
              color: Color(0xffe1e2eb),
              size: 20,
            ),
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Quay lại',
          ),
          const Text(
            'HỒ SƠ CÁ NHÂN',
            style: TextStyle(
              color: Color(0xffffc174),
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.support_agent,
              color: Color(0xffffc174),
              size: 22,
            ),
            onPressed: () => _showInfoDialog(
              'Thông tin hỗ trợ',
              'Nếu có sự cố, hãy liên hệ nhóm phát triển dự án PRM393 qua kênh của lớp.',
            ),
            tooltip: 'Thông tin hỗ trợ',
          ),
        ],
      ),
    );
  }

  Widget _buildProfileHeroCard(
    String shortUid,
    bool isBlocked, {
    String? nickname,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xff1d2026),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x22ffc174)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              // VIP Avatar Frame with Halo
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xffffc174),
                          Color(0xfff59e0b),
                          Color(0xffffb95f),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xffffc174).withValues(alpha: 0.4),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 68,
                    height: 68,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xff0b0e14),
                    ),
                    child: const Icon(
                      Icons.person,
                      color: Color(0xffffc174),
                      size: 40,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),

              // Name & Metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            (nickname?.trim().isNotEmpty == true
                                    ? nickname!.trim()
                                    : widget.user.email?.split('@').first ??
                                          'Người chơi')
                                .toUpperCase(),
                            style: const TextStyle(
                              color: Color(0xffffc174),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (widget.user.emailVerified)
                          const Icon(
                            Icons.verified,
                            color: Color(0xffffc174),
                            size: 16,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xff272a31),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.diamond,
                            color: Color(0xffffb95f),
                            size: 12,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            widget.isAdmin
                                ? 'Quản Trị Viên Hệ Thống'
                                : 'Người chơi',
                            style: const TextStyle(
                              color: Color(0xffffc174),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        InkWell(
                          onTap: _copyUserId,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xff0b0e14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '#$shortUid',
                                  style: const TextStyle(
                                    color: Color(0xffe1e2eb),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  _copied ? Icons.check : Icons.content_copy,
                                  color: const Color(0xffffc174),
                                  size: 12,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isBlocked)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xff93000a),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'ĐANG KHÓA',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWalletCard(int balance, {bool forceHidden = false}) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xff272a31), Color(0xff1d2026), Color(0xff0b0e14)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x33ffc174)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(
                        Icons.account_balance_wallet,
                        color: Color(0xffffc174),
                        size: 16,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'SỐ DƯ KHẢ DỤNG',
                        style: TextStyle(
                          color: Color(0xffa08e7a),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        !forceHidden && _isBalanceVisible
                            ? formatCurrencyAmount(balance)
                            : '••••••••••••',
                        style: const TextStyle(
                          color: Color(0xffffc174),
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'VNĐ',
                        style: TextStyle(
                          color: Color(0xffffddb8),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (!forceHidden)
                        IconButton(
                          iconSize: 18,
                          padding: const EdgeInsets.only(left: 6),
                          constraints: const BoxConstraints(),
                          icon: Icon(
                            _isBalanceVisible
                                ? Icons.visibility
                                : Icons.visibility_off,
                            color: const Color(0xffa08e7a),
                          ),
                          onPressed: () => setState(
                            () => _isBalanceVisible = !_isBalanceVisible,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showInfoDialog(
                'Quy tắc điểm mô phỏng',
                'Số dư trong ứng dụng chỉ là điểm học tập, không có giá trị quy đổi và không hỗ trợ nạp/rút tiền thật.',
              ),
              icon: const Icon(Icons.info_outline, size: 18),
              label: const Text('Quy tắc điểm mô phỏng'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperationalShortcuts() {
    return Row(
      children: [
        _buildShortcutItem(
          icon: Icons.casino,
          iconBg: const Color(0xff410004),
          iconColor: const Color(0xffffb3ad),
          label: 'Lịch Sử Cược',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PointActivityScreen(userId: widget.user.uid),
            ),
          ),
        ),
        _buildShortcutItem(
          icon: Icons.leaderboard,
          iconBg: const Color(0xff003824),
          iconColor: const Color(0xff56e5a9),
          label: 'Bảng Xếp Hạng',
          onTap: _showLeaderboardSheet,
        ),
      ],
    );
  }

  Widget _buildShortcutItem({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 4),
                  ],
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xffe1e2eb),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsMenu() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xff1d2026),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x1affffff)),
      ),
      child: Column(
        children: [
          _buildMenuRow(
            icon: Icons.manage_accounts,
            title: 'Chỉnh Sửa Hồ Sơ',
            subtitle: 'Biệt danh, giới thiệu và khung đại diện',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EditProfileScreen(user: widget.user),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0x1affffff)),
          _buildMenuRow(
            icon: Icons.lock_reset,
            title: 'Đổi Mật Khẩu & Bảo Mật',
            subtitle: 'Đổi mật khẩu tài khoản',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ChangePasswordScreen(user: widget.user),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0x1affffff)),
          _buildMenuRow(
            icon: Icons.tune,
            title: 'Cài Đặt Tài Khoản',
            subtitle: 'Bảo mật, quyền riêng tư và tùy chọn demo',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AccountSettingsScreen(user: widget.user),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0x1affffff)),
          _buildMenuRow(
            icon: Icons.info_outline,
            title: 'Giới Thiệu Ứng Dụng',
            subtitle: 'Thông tin và tính năng của bản demo',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AboutAppScreen()),
            ),
          ),
          const Divider(height: 1, color: Color(0x1affffff)),
          _buildMenuRow(
            icon: Icons.policy_outlined,
            title: 'Điều Khoản Sử Dụng',
            subtitle: 'Quy tắc và giới hạn của bản demo điểm VNĐ',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TermsOfUseScreen()),
            ),
          ),
          const Divider(height: 1, color: Color(0x1affffff)),
          _buildMenuRow(
            icon: Icons.privacy_tip_outlined,
            title: 'Chính Sách Bảo Mật',
            subtitle: 'Dữ liệu tài khoản và môi trường demo',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PrivacyPolicyScreen(user: widget.user),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0x1affffff)),
          _buildMenuRow(
            icon: Icons.settings,
            title: 'Cài Đặt Ứng Dụng',
            subtitle: 'Âm thanh, hiển thị, thông báo và hệ thống',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AppSettingsScreen(),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0x1affffff)),
          _buildMenuRow(
            icon: Icons.support_agent,
            title: 'Thông Tin Hỗ Trợ',
            subtitle: 'Kênh liên hệ nhóm phát triển',
            onTap: () => _showInfoDialog(
              'Thông tin hỗ trợ',
              'Nếu có sự cố, hãy liên hệ nhóm phát triển dự án PRM393 qua kênh của lớp.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuRow({
    required IconData icon,
    required String title,
    required String subtitle,
    String? trailingBadge,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xff272a31),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: const Color(0xffffc174), size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Color(0xffe1e2eb),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (trailingBadge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xff003824),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            trailingBadge,
                            style: const TextStyle(
                              color: Color(0xff56e5a9),
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xffa08e7a),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xffa08e7a), size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoutButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xffffb4ab),
          side: const BorderSide(color: Color(0x44ffb4ab)),
          backgroundColor: const Color(0xff690005).withValues(alpha: 0.15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        onPressed: () async {
          Navigator.of(context).pop();
          await FirebaseAuth.instance.signOut();
        },
        icon: const Icon(Icons.logout, size: 18),
        label: const Text(
          'ĐĂNG XUẤT TÀI KHOẢN',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }

  Widget _buildAppFooter() {
    return Column(
      children: const [
        Text(
          'Tỉu Xài • Dự án PRM393',
          style: TextStyle(color: Color(0xff534434), fontSize: 11),
        ),
        SizedBox(height: 2),
        Text(
          'Dự án điểm ảo phục vụ học tập PRM393 • Nghiêm cấm mọi hành vi cờ bạc tiền thật',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xff534434), fontSize: 10),
        ),
      ],
    );
  }
}
