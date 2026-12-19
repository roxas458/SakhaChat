class ChatSummary {
 const ChatSummary({required this.id,required this.kind,required this.title});
 final int id;
 final String kind,title;
 factory ChatSummary.fromJson(Map<String,dynamic> row){
 final kind=row['kind'];if(kind!='direct'&&kind!='group')throw FormatException('Unknown chat kind');
 return ChatSummary(id:row['id'] as int,kind:kind as String,title:row['title'] as String);
 }
}
