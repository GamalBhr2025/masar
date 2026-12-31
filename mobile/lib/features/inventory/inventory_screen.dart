import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class InventoryScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;

  const InventoryScreen({
    super.key,
    required this.api,
    required this.currentUser,
  });

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _loading = true;
  bool _lowOnly = false;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  int _lowCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.getInventory(lowOnly: _lowOnly);
      if (!mounted) return;
      setState(() {
        _items = (res['items'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _lowCount = (res['low_stock_count'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _adjust(Map<String, dynamic> item, int delta) async {
    final id = (item['id'] as num).toInt();
    try {
      final res = await widget.api.adjustInventory(id, delta);
      if (!mounted) return;
      final msg = (res['message'] as String?) ?? 'تم تحديث الرصيد';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: res['suggest_purchase'] == true ? AppColors.warning : AppColors.success,
        ),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
      );
    }
  }

  Future<void> _addItemDialog() async {
    final skuCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '5');
    final minCtrl = TextEditingController(text: '3');
    final priceCtrl = TextEditingController(text: '0');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة صنف / قطعة غيار'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم القطعة *')),
              const SizedBox(height: 8),
              TextField(controller: skuCtrl, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'الكود SKU (اختياري)')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية'))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: minCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الحد الأدنى'))),
                ],
              ),
              const SizedBox(height: 8),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر الوحدة')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        await widget.api.createInventoryItem(
          name: nameCtrl.text.trim(),
          sku: skuCtrl.text.trim(),
          quantity: int.tryParse(qtyCtrl.text.trim()) ?? 0,
          minQuantity: int.tryParse(minCtrl.text.trim()) ?? 3,
          unitPrice: double.tryParse(priceCtrl.text.trim()) ?? 0,
        );
        if (mounted) _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMgr = widget.currentUser.isManager;
    return Scaffold(
      appBar: AppBar(
        title: const Text('المخزون وقطع الغيار'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: isMgr
          ? FloatingActionButton.extended(
              onPressed: _addItemDialog,
              icon: const Icon(Icons.add_rounded),
              label: const Text('إضافة صنف'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('الكل'),
                  selected: !_lowOnly,
                  onSelected: (_) {
                    setState(() => _lowOnly = false);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text('نقص مخزون ($_lowCount)'),
                  selected: _lowOnly,
                  selectedColor: AppColors.warningSoft,
                  onSelected: (_) {
                    setState(() => _lowOnly = true);
                    _load();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EmptyState(icon: Icons.error_outline, message: _error!)
                    : _items.isEmpty
                        ? const EmptyState(icon: Icons.inventory_2_outlined, message: 'لا توجد أصناف مطابقة')
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: _items.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final item = _items[i];
                                final qty = (item['quantity'] as num?)?.toInt() ?? 0;
                                final minQty = (item['min_quantity'] as num?)?.toInt() ?? 0;
                                final isLow = item['is_low_stock'] == true || qty <= minQty;
                                final unit = (item['unit_label'] as String?) ?? 'قطعة';
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${item['name'] ?? ''}',
                                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${item['sku'] ?? ''} • ${item['category'] ?? ''}',
                                                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            StatusBadge(
                                              label: isLow ? 'نقص ($qty)' : 'متوفر ($qty)',
                                              color: isLow ? AppColors.warning : AppColors.success,
                                              backgroundColor: isLow ? AppColors.warningSoft : AppColors.successSoft,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Text(
                                              'الحد الأدنى: $minQty $unit',
                                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                            ),
                                            const Spacer(),
                                            IconButton.outlined(
                                              visualDensity: VisualDensity.compact,
                                              tooltip: 'صرف 1',
                                              onPressed: qty > 0 ? () => _adjust(item, -1) : null,
                                              icon: const Icon(Icons.remove_rounded, size: 18),
                                            ),
                                            const SizedBox(width: 6),
                                            Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                            const SizedBox(width: 6),
                                            IconButton.outlined(
                                              visualDensity: VisualDensity.compact,
                                              tooltip: 'توريد 1',
                                              onPressed: () => _adjust(item, 1),
                                              icon: const Icon(Icons.add_rounded, size: 18),
                                            ),
                                          ],
                                        ),
                                        if (isLow) ...[
                                          const SizedBox(height: 8),
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton.icon(
                                              onPressed: () {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text('تم تجهيز تنبيه شراء للصنف: ${item['name']}'),
                                                    backgroundColor: AppColors.primary,
                                                  ),
                                                );
                                              },
                                              icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                                              label: const Text('اقتراح طلب شراء سريع'),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
