import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sakhachat/main.dart';
import 'package:sakhachat/api.dart';
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});
  SharedPreferences.setMockInitialValues({});
  testWidgets('login and language switch',(tester)async{
    await tester.pumpWidget(const SakhaApp());
    expect(find.text('SakhaChat'),findsOneWidget);
    expect(find.text('Войти'),findsOneWidget);
    await tester.tap(find.text('SAH'));
    await tester.pumpAndSettle();
    expect(find.text('Киир'),findsOneWidget);
  });
  test('chat route',(){final api=Api('https://example.com');expect(api.path({'kind':'group','id':7}),'/api/v2/chats/group/7/messages');api.client.close();});
}
