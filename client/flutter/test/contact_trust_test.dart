import 'package:flutter_test/flutter_test.dart';
import 'package:sakhachat/contact_trust.dart';
void main(){
 test('device-set fingerprint is order independent and detects replacement',(){
 final a={'signing_key':'a','exchange_key':'b'},b={'signing_key':'c','exchange_key':'d'};
 expect(ContactTrust.fingerprint([a,b]),ContactTrust.fingerprint([b,a]));
 expect(ContactTrust.fingerprint([a,b]),isNot(ContactTrust.fingerprint([a])));
 expect(()=>ContactTrust.fingerprint([]),throwsStateError);
 });
}
