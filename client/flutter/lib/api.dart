import 'dart:convert';
import 'package:http/http.dart' as http;
typedef Json = Map<String,dynamic>;
class ApiError implements Exception {const ApiError(this.status,this.message);final int status;final Object message;@override String toString()=>message.toString();}
class Api {
  Api(this.origin);
  final String origin;
  String? token;
  final client=http.Client();
  Future<dynamic> call(String path,{String method='GET',Json? body,Map<String,String>? query}) async {
    final req=http.Request(method,Uri.parse(origin+path).replace(queryParameters:query));
    req.followRedirects=false;
    req.headers['Accept']='application/json';
    if(token!=null)req.headers['Authorization']='Bearer ${token!}';
    if(body!=null){req.headers['Content-Type']='application/json';req.body=jsonEncode(body);}
    final r=await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds:15))).timeout(const Duration(seconds:20));
    final data=jsonDecode(utf8.decode(r.bodyBytes));
    if(r.statusCode<200||r.statusCode>=300)throw ApiError(r.statusCode,data is Map?data['error']??r.statusCode:r.statusCode);
    return data;
  }
  Future<Json> signIn(String username,String password,String? name)async{
    final r=await call(name==null?'/api/login':'/api/register',method:'POST',body:{'username':username,'password':password,if(name!=null)'displayName':name}) as Json;
    token=r['token'] as String;return r['user'] as Json;
  }
  Future<List<Json>> chats([String q=''])async{
    if(q.length>=3)return [for(final x in await call('/api/users',query:{'q':q}) as List){...x as Json,'kind':'direct','title':x['displayName']}];
    final r=await Future.wait([call('/api/chats'),call('/api/groups')]);
    return [for(final x in r[0] as List){...x as Json,'kind':'direct','title':x['displayName']},for(final x in r[1] as List){...x as Json,'kind':'group','title':x['name']}];
  }
  String path(Json chat)=>'/api/v2/chats/${chat['kind']}/${chat['id']}/messages';
}
