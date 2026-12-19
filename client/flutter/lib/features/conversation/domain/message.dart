class SakhaMessage {
 const SakhaMessage({required this.id,required this.text,required this.senderId,required this.createdAt, this.edited=false, this.raw=const {}});
 final Map<String,dynamic> raw;
 final int id,senderId;final String text;final DateTime? createdAt;final bool edited;
 factory SakhaMessage.fromJson(Map<String,dynamic> j)=>SakhaMessage(id:j['id'] as int,text:(j['text']??'') as String,senderId:(j['senderId']??j['sender_id']) as int,createdAt:DateTime.tryParse((j['createdAt']??j['created_at']??'').toString()),edited:j['edited']==true||j['edited_at']!=null,raw:Map<String,dynamic>.unmodifiable(j));
}
