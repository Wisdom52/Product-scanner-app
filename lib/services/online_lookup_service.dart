import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../models/product.dart';

/// Service to query the online master barcode database
class OnlineLookupService {
  static final OnlineLookupService instance = OnlineLookupService._internal();
  OnlineLookupService._internal();

  /// Query the online master database (Open Food Facts / global barcode registry)
  Future<Product?> lookupBarcode(String barcode) async {
    final cleanBarcode = barcode.trim();
    if (cleanBarcode.isEmpty) return null;

    try {
      final uri = Uri.parse('https://world.openfoodfacts.org/api/v2/product/$cleanBarcode.json');
      // Browsers do not allow overriding User-Agent, so only send it natively.
      const headers = kIsWeb
          ? <String, String>{}
          : {'User-Agent': 'StockPulseApp/1.0 (Android; FMCG Retail)'};

      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

        if (data['status'] == 1 && data['product'] != null) {
          final prod = data['product'] as Map<String, dynamic>;
          final name = prod['product_name'] as String? ??
              prod['product_name_en'] as String? ??
              '';

          if (name.trim().isNotEmpty) {
            final brand = (prod['brands'] as String? ?? '').split(',').first.trim();
            final unitSize = prod['quantity'] as String? ?? 'Standard';
            final rawCat = (prod['categories'] as String? ?? '').split(',').first.trim();

            return Product(
              barcode: cleanBarcode,
              name: name.trim(),
              brand: brand.isNotEmpty ? brand : 'General',
              category: _mapCategory(rawCat),
              unitSize: unitSize.isNotEmpty ? unitSize : 'Standard',
            );
          }
        }
      }
      return null;
    } catch (_) {
      // Offline, timeout, or lookup missed
      return null;
    }
  }

  static String _mapCategory(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('dairy') || lower.contains('milk') || lower.contains('cheese') || lower.contains('yogurt')) {
      return 'Dairy & Chilled';
    }
    if (lower.contains('beverage') || lower.contains('drink') || lower.contains('juice') || lower.contains('tea') || lower.contains('coffee') || lower.contains('water')) {
      return 'Beverages';
    }
    if (lower.contains('snack') || lower.contains('biscuit') || lower.contains('candy') || lower.contains('chocolate') || lower.contains('chip')) {
      return 'Snacks & Confectionery';
    }
    if (lower.contains('spice') || lower.contains('seasoning') || lower.contains('sauce') || lower.contains('condiment')) {
      return 'Spices & Seasoning';
    }
    if (lower.contains('soap') || lower.contains('shampoo') || lower.contains('cosmetic') || lower.contains('personal')) {
      return 'Personal Care';
    }
    if (lower.contains('clean') || lower.contains('detergent') || lower.contains('laundry') || lower.contains('household')) {
      return 'Household & Laundry';
    }
    if (lower.contains('flour') || lower.contains('grain') || lower.contains('rice') || lower.contains('staple') || lower.contains('pasta')) {
      return 'Food & Staples';
    }
    return raw.isNotEmpty ? raw : 'Food & Staples';
  }
}
