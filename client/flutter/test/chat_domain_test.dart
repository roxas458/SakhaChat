import 'package:flutter_test/flutter_test.dart';
import 'package:sakhachat/features/chats/domain/chat.dart';
void main(){
 test('chat summary validates kind',(){
 expect(ChatSummary.fromJson({'id':1,'kind':'direct','title':'Test'}).id,1);
 expect(()=>ChatSummary.fromJson({'id':1,'kind':'invalid','title':'Test'}),throwsFormatException);
 });
}
