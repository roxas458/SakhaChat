import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sakhachat/native_protocol.dart';
void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 test('missing native implementation fails closed',()async{
 expect(await NativeProtocol.available(),false);
 await expectLater(NativeProtocol.encrypt('peer',Uint8List(1)),throwsStateError);
 await expectLater(NativeProtocol.decrypt('peer',Uint8List(1)),throwsStateError);
 });
}
