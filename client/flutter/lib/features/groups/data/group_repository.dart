import '../../../api.dart';
import '../domain/group.dart';
class GroupRepository {
 GroupRepository(this.api);final Api api;
 Future<Json> detail(int id)async=>await api.call('/api/groups/$id') as Json;
 Future<dynamic> rename(int id,String name)=>api.call('/api/groups/$id',method:'PATCH',body:{'name':name});
 Future<List<SakhaGroup>> list()async{final rows=await api.call('/api/groups') as List;return rows.map((x)=>SakhaGroup.fromJson(x as Map<String,dynamic>)).toList(growable:false);}
}
