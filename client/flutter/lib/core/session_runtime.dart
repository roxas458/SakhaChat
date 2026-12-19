import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api.dart';

class SessionRuntime {
 SessionRuntime({FlutterSecureStorage? storage,Api Function(String)? factory}):storage=storage??const FlutterSecureStorage(),factory=factory??Api.new;
 final FlutterSecureStorage storage;
 final Api Function(String) factory;
 Api? api;
 Json? user;
 Future<void> persist(Api client,bool remember)async{
 if(remember&&Uri.parse(client.origin).scheme=='https'){
 await storage.write(key:'session',value:jsonEncode({'origin':client.origin,'token':client.token}));
 }else{await storage.delete(key:'session');}
 }
 void adopt(Api client,Json profile){if(!identical(api,client))api?.client.close();api=client;user=profile;}
 void close(){api?.client.close();api=null;user=null;}
}
