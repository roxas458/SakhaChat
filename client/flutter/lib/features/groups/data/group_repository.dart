import '../../../api.dart';
import '../domain/group.dart';
class GroupRepository {
 GroupRepository(this.api);final Api api;
 Future<List<SakhaGroup>> list()async{final rows=await api.call('/api/groups') as List;return rows.map((x)=>SakhaGroup.fromJson(x as Map<String,dynamic>)).toList(growable:false);}
}
