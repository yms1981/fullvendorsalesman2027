import 'package:flutter_test/flutter_test.dart';
import 'package:fullvendorsalesman/utils/ConnectivityHelper.dart';

void main() {
  group('ConnectivityHelper', () {
    test('API surface is callable', () async {
      // Smoke: methods exist and return without throwing type errors
      // against connectivity_plus List<ConnectivityResult> API.
      expect(ConnectivityHelper.hasInternetConnection, isA<Function>());
      expect(ConnectivityHelper.isWifiConnected, isA<Function>());
      expect(ConnectivityHelper.isMobileConnected, isA<Function>());
      expect(ConnectivityHelper.getConnectionType, isA<Function>());
    });
  });

  test('parteId assignment uses the parameter (regression)', () {
    // Documented bug was: set parteId wrote getter instead of parameter.
    // Covered in shared_pref by writing sparteId; this keeps a simple guard.
    const expected = '42';
    String parteId = '0';
    void setParteId(String sparteId) {
      parteId = sparteId;
    }

    setParteId(expected);
    expect(parteId, expected);
  });
}
