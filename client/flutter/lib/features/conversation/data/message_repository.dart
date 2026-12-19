import '../../../api.dart';
import '../domain/message.dart';
class MessageRepository {
 MessageRepository(this.api);final Api api;
 Future<List<SakhaMessage>> page(Map<String,dynamic> chat,{int limit=40,int? before})async{
 final path=api.path(chat);final result=await api.call(path,query:{'limit':'$limit',if(before!=null)'before':'$before'}) as Map<String,dynamic>;
 final rows=(result['messages']??result['items']??[]) as List;
 return rows.map((x)=>SakhaMessage.fromJson(x as Map<String,dynamic>)).toList(growable:false);
 }
}
