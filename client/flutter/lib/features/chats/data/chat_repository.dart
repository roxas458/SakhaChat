import '../../../api.dart';
import '../domain/chat.dart';
class ChatRepository {
 ChatRepository(this.api);
 final Api api;
 Future<List<ChatSummary>> list([String query=''])async=>(await api.chats(query)).map(ChatSummary.fromJson).toList(growable:false);
}
