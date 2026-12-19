import '../../../api.dart';
import '../domain/chat.dart';
import '../../users/data/user_repository.dart';
class ChatRepository {
 ChatRepository(this.api);
 final Api api;
 Future<List<ChatSummary>> list([String query=''])async{if(query.length>=3)return (await UserRepository(api).search(query)).map((u)=>ChatSummary(id:u.id,kind:'direct',title:u.displayName)).toList(growable:false);return (await api.chats()).map(ChatSummary.fromJson).toList(growable:false);}
}
