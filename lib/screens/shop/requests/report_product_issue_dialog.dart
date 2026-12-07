import 'package:flutter/material.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/remote_catalog_service.dart';
import '../../../theme/app_colors.dart';

/// Lets a merchant tell the StockPulse admin that a product's catalog details
/// (name, brand, category or size) are wrong, with the corrected values.
class ReportProductIssueDialog extends StatefulWidget {
  final ShopItem item;
  final Shop shop;
  const ReportProductIssueDialog({super.key, required this.item, required this.shop});

  static Future<void> show(BuildContext context, {required ShopItem item, required Shop shop}) {
    return showDialog(context: context, builder: (_) => ReportProductIssueDialog(item: item, shop: shop));
  }

  @override
  State<ReportProductIssueDialog> createState() => _ReportProductIssueDialogState();
}

class _ReportProductIssueDialogState extends State<ReportProductIssueDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item.productName);
  late final _brand = TextEditingController(text: widget.item.brand);
  late final _category = TextEditingController(text: widget.item.category);
  late final _unit = TextEditingController(text: widget.item.unitSize);
  final _notes = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    for (final c in [_name, _brand, _category, _unit, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _changed =>
      _name.text.trim() != widget.item.productName ||
      _brand.text.trim() != widget.item.brand ||
      _category.text.trim() != widget.item.category ||
      _unit.text.trim() != widget.item.unitSize;

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_changed && _notes.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Change a field or describe what is wrong.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      final result = await RemoteCatalogService.instance.submitProductRequest(
        kind: 'correction',
        barcode: widget.item.barcode,
        name: _name.text,
        brand: _brand.text,
        category: _category.text,
        unitSize: _unit.text,
        notes: _notes.text,
        shop: widget.shop,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: AppColors.tagGreenText,
        content: Text(result == RequestSubmitResult.sent
            ? 'Thanks! The StockPulse team will review your correction.'
            : 'You are offline. Your correction will be sent automatically.'),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.error),
      );
    }
  }

  Widget _field(String label, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextFormField(
          controller: c,
          decoration: InputDecoration(labelText: label),
          validator: (v) => (v == null || v.trim().isEmpty) ? '$label is required' : null,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Report wrong details'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Barcode ${widget.item.barcode}. Fix what is wrong; the StockPulse team reviews it and updates the '
                  'catalog for every shop.',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 14),
                _field('Product name', _name),
                _field('Brand', _brand),
                _field('Category', _category),
                _field('Unit / package size', _unit),
                TextField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'What is wrong? (optional)'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _sending ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _sending ? null : _send,
          child: Text(_sending ? 'Sending…' : 'Send to StockPulse'),
        ),
      ],
    );
  }
}
