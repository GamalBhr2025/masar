import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';

class StickerAndReceiptScreen extends StatefulWidget {
  final String initialCompany;
  final String initialTicketNumber;
  final String initialTitle;
  final String initialClient;
  final String initialPhone;

  const StickerAndReceiptScreen({
    super.key,
    this.initialCompany = 'مسار — الدعم الفني',
    this.initialTicketNumber = 'TK-2041',
    this.initialTitle = 'صيانة دورية وفحص شامل',
    this.initialClient = 'شركة النيل المالية',
    this.initialPhone = '+20 100 111 2201',
  });

  @override
  State<StickerAndReceiptScreen> createState() => _StickerAndReceiptScreenState();
}

class _StickerAndReceiptScreenState extends State<StickerAndReceiptScreen> {
  int _tab = 0; // 0 = Sticker, 1 = Thermal Receipt (5.7 - 7.9 cm)

  late final TextEditingController _companyCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _clientCtrl;
  late final TextEditingController _phoneCtrl;

  // Sticker settings
  double _stkW = 50;
  double _stkH = 30;
  bool _showCompany = true;
  bool _showClient = true;
  bool _showPhone = true;
  bool _showDate = true;
  bool _showQr = true;

  // Thermal Receipt width in mm (57mm = 5.7cm .. 79mm = 7.9cm)
  double _receiptWidthMm = 58;

  @override
  void initState() {
    super.initState();
    _companyCtrl = TextEditingController(text: widget.initialCompany);
    _codeCtrl = TextEditingController(text: widget.initialTicketNumber);
    _titleCtrl = TextEditingController(text: widget.initialTitle);
    _clientCtrl = TextEditingController(text: widget.initialClient);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
  }

  @override
  void dispose() {
    _companyCtrl.dispose();
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    _clientCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyPrintSummary(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم نسخ بيانات $label للطباعة'), backgroundColor: AppColors.success),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تصميم ملصق وإيصال حراري'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => setState(() => _tab = 0),
                  icon: Icon(Icons.label_outline_rounded, color: _tab == 0 ? AppColors.primary : AppColors.textMuted),
                  label: Text('ملصق / ملصق التعريف', style: TextStyle(fontWeight: _tab == 0 ? FontWeight.w800 : FontWeight.w500)),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: () => setState(() => _tab = 1),
                  icon: Icon(Icons.receipt_long_rounded, color: _tab == 1 ? AppColors.primary : AppColors.textMuted),
                  label: Text('إيصال 5.7–7.9 سم', style: TextStyle(fontWeight: _tab == 1 ? FontWeight.w800 : FontWeight.w500)),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (_tab == 0) _buildStickerTab() else _buildReceiptTab(),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('بيانات الطباعة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 8),
                  TextField(controller: _companyCtrl, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'اسم الشركة')),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _codeCtrl, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'رقم المهمة / الجهاز'))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _phoneCtrl, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'هاتف الدعم'))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: _titleCtrl, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'الوصف المختصر / الخدمة')),
                  const SizedBox(height: 8),
                  TextField(controller: _clientCtrl, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'اسم العميل / الفرع')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStickerTab() {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('معاينة الملصق التعريف:', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Center(
          child: Container(
            width: (_stkW * 4.2).clamp(180, 320),
            constraints: BoxConstraints(minHeight: (_stkH * 3.8).clamp(110, 220)),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.black, width: 2),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_showCompany)
                      Expanded(child: Text(_companyCtrl.text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
                    Text(_codeCtrl.text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                  ],
                ),
                const Divider(height: 10, color: Colors.black),
                Text(_titleCtrl.text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                if (_showClient) Text('العميل: ${_clientCtrl.text}', style: const TextStyle(fontSize: 11.5)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_showPhone) Text('دعم: ${_phoneCtrl.text}', style: const TextStyle(fontSize: 10.5)),
                        if (_showDate) Text('التاريخ: $today', style: const TextStyle(fontSize: 10.5)),
                      ],
                    ),
                    if (_showQr)
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(border: Border.all(color: Colors.black)),
                        child: const Icon(Icons.qr_code_2_rounded, size: 32, color: Colors.black),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          children: [
            for (final preset in [(40.0, 30.0), (50.0, 30.0), (60.0, 40.0), (70.0, 50.0)])
              ChoiceChip(
                label: Text('${preset.$1.toInt()}×${preset.$2.toInt()} مم'),
                selected: _stkW == preset.$1 && _stkH == preset.$2,
                onSelected: (_) => setState(() {
                  _stkW = preset.$1;
                  _stkH = preset.$2;
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            FilterChip(label: const Text('الشركة'), selected: _showCompany, onSelected: (v) => setState(() => _showCompany = v)),
            FilterChip(label: const Text('العميل'), selected: _showClient, onSelected: (v) => setState(() => _showClient = v)),
            FilterChip(label: const Text('الهاتف'), selected: _showPhone, onSelected: (v) => setState(() => _showPhone = v)),
            FilterChip(label: const Text('التاريخ'), selected: _showDate, onSelected: (v) => setState(() => _showDate = v)),
            FilterChip(label: const Text('QR'), selected: _showQr, onSelected: (v) => setState(() => _showQr = v)),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _copyPrintSummary(
            '${_companyCtrl.text} | ${_codeCtrl.text}\n${_titleCtrl.text}\nالعميل: ${_clientCtrl.text}\nدعم: ${_phoneCtrl.text}\nالمقاس: ${_stkW.toInt()}x${_stkH.toInt()}mm',
            'الملصق',
          ),
          icon: const Icon(Icons.print_rounded),
          label: Text('طباعة / نسخ بيانات الملصق (${_stkW.toInt()}×${_stkH.toInt()} مم)'),
        ),
      ],
    );
  }

  Widget _buildReceiptTab() {
    final cm = (_receiptWidthMm / 10).toStringAsFixed(1);
    final today = DateTime.now().toIso8601String().substring(0, 16).replaceFirst('T', ' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('مقاس الإيصال الحراري: $cm سم (${_receiptWidthMm.toInt()} mm)', style: const TextStyle(fontWeight: FontWeight.w800)),
                Slider(
                  min: 57,
                  max: 79,
                  divisions: 22,
                  value: _receiptWidthMm,
                  label: '$cm سم',
                  onChanged: (v) => setState(() => _receiptWidthMm = v),
                ),
                Wrap(
                  spacing: 6,
                  children: [57.0, 58.0, 72.0, 79.0]
                      .map((w) => ChoiceChip(
                            label: Text('${(w / 10).toStringAsFixed(1)} سم'),
                            selected: _receiptWidthMm.round() == w.round(),
                            onSelected: (_) => setState(() => _receiptWidthMm = w),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: (_receiptWidthMm * 3.5).clamp(200, 290),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.black54),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
            ),
            child: Column(
              children: [
                Text(_companyCtrl.text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                Text('إيصال خدمة عملاء ($cm سم)', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                const Divider(),
                _rcpRow('رقم الطلب', _codeCtrl.text),
                _rcpRow('التاريخ', today),
                _rcpRow('العميل', _clientCtrl.text),
                _rcpRow('الهاتف', _phoneCtrl.text),
                const Divider(),
                Align(alignment: Alignment.centerRight, child: Text(_titleCtrl.text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                const Divider(),
                const Icon(Icons.qr_code_2_rounded, size: 54, color: Colors.black),
                const Text('شكراً لتعاملكم معنا', style: TextStyle(fontSize: 10.5)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _copyPrintSummary(
            '${_companyCtrl.text}\nإيصال حراري ($cm سم)\nرقم الطلب: ${_codeCtrl.text}\nالعميل: ${_clientCtrl.text}\nالخدمة: ${_titleCtrl.text}\nدعم: ${_phoneCtrl.text}',
            'الإيصال الحراري',
          ),
          icon: const Icon(Icons.print_rounded),
          label: Text('طباعة / نسخ الإيصال ($cm سم)'),
        ),
      ],
    );
  }

  Widget _rcpRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('$k:', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          Flexible(child: Text(v, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}
