import '../../../api.dart';
import '../domain/user.dart';
class UserRepository {
 UserRepository(this.api);final Api api;
 Future<List<SakhaUser>> search(String query)async{final rows=await api.call('/api/users',query:{'q':query}) as List;return rows.map((x)=>SakhaUser.fromJson(x as Map<String,dynamic>)).toList(growable:false);}
}
