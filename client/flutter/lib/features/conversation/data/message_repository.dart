import '../../../api.dart';
import '../domain/message.dart';
class MessageRepository {
 MessageRepository(this.api);final Api api;
 Future<Json> rawPage(Json chat,{int limit=40,int? before,String query='',bool pinned=false})async=>await api.call(api.path(chat),query:{'limit':'$limit',if(before!=null)'before':'$before',if(query.isNotEmpty)'q':query,if(pinned)'pinned':'1'}) as Json;
 Future<List<SakhaMessage>> page(Map<String,dynamic> chat,{int limit=40,int? before})async{
 final path=api.path(chat);final result=await api.call(path,query:{'limit':'$limit',if(before!=null)'before':'$before'}) as Map<String,dynamic>;
 final rows=(result['messages']??result['items']??[]) as List;
 return rows.map((x)=>SakhaMessage.fromJson(x as Map<String,dynamic>)).toList(growable:false);
 }
}
