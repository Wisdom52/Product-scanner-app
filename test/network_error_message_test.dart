import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:product_scanner_app/services/shop_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  test('server-side errors are not reported as a connection problem', () {
    final msg = ShopAuthService.networkErrorMessage(
      const PostgrestException(message: 'Could not find the function', code: 'PGRST202'),
    );
    expect(msg, isNot(contains('internet')));
    expect(msg, contains('server'));
  });

  test('timeouts and network failures ask the user to check their connection', () {
    expect(ShopAuthService.networkErrorMessage(TimeoutException('slow')), contains('internet'));
    expect(ShopAuthService.networkErrorMessage(Exception('socket closed')), contains('internet'));
  });
}
