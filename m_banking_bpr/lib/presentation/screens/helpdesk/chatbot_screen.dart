import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../helpdesk/cs_voice_call_screen.dart';
import '../helpdesk/helpdesk_screen.dart';
import '../product/product_catalog_screen.dart';
import '../product/simulation_screen.dart';

class _ChatMessage {
  final String text;
  final bool isUser;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.actionLabel,
    this.onAction,
  });
}

/// Chatbot Interaktif DMB Assistant (Pak Franky #9).
class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key});

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMessage> _messages = [];

  static const _quickPrompts = [
    'Simulasi Kredit',
    'Simulasi Deposito',
    'Produk Tabungan',
    'Batas Pengajuan',
    'Lupa Password',
    'Hubungi CS',
  ];

  @override
  void initState() {
    super.initState();
    _messages.add(
      const _ChatMessage(
        isUser: false,
        text: 'Halo! Saya Asisten DMB. Ada yang bisa saya bantu hari ini?\n'
            'Anda dapat menanyakan simulasi kredit/deposito, produk Bank DMB, aktivasi, atau layanan nasabah.',
      ),
    );
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _send(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return;
    _inputCtrl.clear();

    setState(() {
      _messages.add(_ChatMessage(text: text, isUser: true));
      _messages.add(_replyFor(text));
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  _ChatMessage _replyFor(String query) {
    final q = query.toLowerCase();
    if (q.contains('kredit') || q.contains('pinjam') || q.contains('angsuran')) {
      return _ChatMessage(
        isUser: false,
        text: 'Anda bisa menghitung estimasi angsuran bulanan (Flat atau Anuitas) lewat menu Simulasi Kredit sebelum mengajukan.',
        actionLabel: 'Buka Simulasi Kredit',
        onAction: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SimulationScreen(initialTab: 0)),
        ),
      );
    }
    if (q.contains('deposito') || q.contains('bunga')) {
      return _ChatMessage(
        isUser: false,
        text: 'Simulasi Deposito membantu menghitung estimasi bunga kotor, pajak PPh 20% (bila > Rp 7,5 Jt), dan total saat jatuh tempo.',
        actionLabel: 'Buka Simulasi Deposito',
        onAction: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SimulationScreen(initialTab: 1)),
        ),
      );
    }
    if (q.contains('produk') || q.contains('tabungan')) {
      return _ChatMessage(
        isUser: false,
        text: 'Bank DMB menyediakan produk Tabungan, Deposito Berjangka, dan Kredit. Anda dapat melihat detail produk pada Katalog Produk.',
        actionLabel: 'Lihat Katalog Produk',
        onAction: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ProductCatalogScreen()),
        ),
      );
    }
    if (q.contains('batas') || q.contains('limit') || q.contains('pengajuan')) {
      return const _ChatMessage(
        isUser: false,
        text: 'Demi keamanan transaksi, setiap nasabah dibatasi maksimal 2 kali pengajuan produk per hari. Batas akan otomatis di-reset pada hari berikutnya.',
      );
    }
    if (q.contains('password') || q.contains('sandi') || q.contains('pin')) {
      return const _ChatMessage(
        isUser: false,
        text: 'Jika lupa kata sandi, gunakan menu "Lupa Kata Sandi?" di halaman Login dengan verifikasi OTP nomor HP terdaftar. Untuk ubah sandi/PIN saat sudah masuk, buka menu Setting → Pengaturan Keamanan.',
      );
    }
    if (q.contains('cs') || q.contains('bantuan') || q.contains('kantor') || q.contains('hubungi')) {
      return _ChatMessage(
        isUser: false,
        text: 'Anda dapat menghubungi Customer Service Bank DMB atau melihat panduan lengkap di halaman Pusat Bantuan.',
        actionLabel: 'Buka Pusat Bantuan',
        onAction: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const HelpdeskScreen()),
        ),
      );
    }
    return _ChatMessage(
      isUser: false,
      text: 'Terima kasih atas pertanyaannya. Untuk bantuan lebih lanjut dari petugas kami, Anda bisa membuka Pusat Bantuan atau memilih topik cepat di bawah.',
      actionLabel: 'Buka Pusat Bantuan',
      onAction: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const HelpdeskScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      appBar: AppBar(
        backgroundColor: AppColors.primaryNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF57DDD3).withValues(alpha: 0.2),
              child: const Icon(Icons.smart_toy_rounded, color: Color(0xFF57DDD3), size: 18),
            ),
            const SizedBox(width: 10),
            Text(
              'Asisten DMB',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Telepon CS Gratis',
            icon: const Icon(Icons.call_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CsVoiceCallScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              itemCount: _messages.length,
              itemBuilder: (_, i) {
                final m = _messages[i];
                return Align(
                  alignment: m.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                    decoration: BoxDecoration(
                      color: m.isUser ? AppColors.primaryNavy : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: m.isUser ? null : Border.all(color: AppColors.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.text,
                          style: TextStyle(
                            color: m.isUser ? Colors.white : AppColors.titleDark,
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        if (m.actionLabel != null && m.onAction != null) ...[
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: m.onAction,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryNavy,
                              side: const BorderSide(color: AppColors.primaryNavy),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            ),
                            child: Text(m.actionLabel!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _quickPrompts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ActionChip(
                label: Text(_quickPrompts[i], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                onPressed: () => _send(_quickPrompts[i]),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.borderLight)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText: 'Tulis pertanyaan Anda...',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => _send(_inputCtrl.text),
                    style: IconButton.styleFrom(backgroundColor: AppColors.primaryNavy),
                    icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
