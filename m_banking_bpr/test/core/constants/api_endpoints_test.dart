import 'package:flutter_test/flutter_test.dart';
import 'package:m_banking_bpr/core/constants/api_endpoints.dart';

void main() {
  test('session and account endpoints match the backend contract', () {
    expect(ApiEndpoints.logout, '/api/v1/auth/logout');
    expect(ApiEndpoints.balance, '/api/v1/account/balance');
    expect(ApiEndpoints.mutations, '/api/v1/account/mutations');
  });
}
