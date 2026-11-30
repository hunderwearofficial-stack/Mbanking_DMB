import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../widgets/auth_ui_kit.dart';
import '../auth/terms_conditions_screen.dart';
import '../helpdesk/helpdesk_screen.dart';
import 'company_profile_screen.dart';
import 'security_settings_screen.dart';

/// Menu Setting sesuai struktur Pak Franky:
/// 1. Pengaturan Keamanan
/// 2. Pusat Bantuan
/// 3. Tentang DMB
/// 4. Syarat dan Ketentuan
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        icon: Icons.shield_outlined,
        title: 'Pengaturan Keamanan',
        subtitle: 'Ubah kata sandi, PIN transaksi, dan biometrik',
        color: AppColors.primaryNavy,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SecuritySettingsScreen()),
        ),
      ),
      (
        icon: Icons.support_agent_rounded,
        title: 'Pusat Bantuan',
        subtitle: 'FAQ, pertanyaan umum, dan layanan nasabah',
        color: AppColors.royalBlue,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const HelpdeskScreen()),
        ),
      ),
      (
        icon: Icons.account_balance_rounded,
        title: 'Tentang DMB',
        subtitle: 'Profil Bank DMB, visi misi, dan jaringan kantor',
        color: const Color(0xFF0E7490),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CompanyProfileScreen()),
        ),
      ),
      (
        icon: Icons.description_outlined,
        title: 'Syarat dan Ketentuan',
        subtitle: 'Ketentuan penggunaan layanan DMB Mobile',
        color: const Color(0xFF1D4ED8),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TermsConditionsScreen(readOnly: true)),
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      appBar: AppBar(
        backgroundColor: AppColors.primaryNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Pengaturan',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryNavy, AppColors.royalBlue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const MyDmbBrandLogo(height: 40, onDark: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pengaturan Aplikasi DMB',
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Kelola keamanan akun, bantuan, dan informasi resmi Bank DMB.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Column(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 68, color: AppColors.borderLight),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: items[i].color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(items[i].icon, color: items[i].color, size: 22),
                    ),
                    title: Text(
                      items[i].title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.titleDark,
                      ),
                    ),
                    subtitle: Text(
                      items[i].subtitle,
                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                    onTap: items[i].onTap,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
