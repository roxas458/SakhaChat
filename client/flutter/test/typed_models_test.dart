import 'package:flutter_test/flutter_test.dart';
import 'package:sakhachat/features/users/domain/user.dart';
import 'package:sakhachat/features/groups/domain/group.dart';
import 'package:sakhachat/features/conversation/domain/message.dart';
void main(){
 test('typed models parse API payloads',(){
 expect(SakhaUser.fromJson({'id':1,'username':'timur','displayName':'Timur'}).displayName,'Timur');
 expect(SakhaGroup.fromJson({'id':2,'name':'Sakha'}).name,'Sakha');
 expect(SakhaMessage.fromJson({'id':3,'text':'hello','senderId':1,'createdAt':'2026-01-01T00:00:00Z'}).senderId,1);
 });
}
