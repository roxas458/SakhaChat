part of '../../main.dart';

class Conversation extends StatefulWidget{
  const Conversation({super.key,required this.api,required this.user,required this.chat,required this.socket,required this.sah});
  final Api api;final Json user,chat;final sio.Socket socket;final bool sah;
  @override State<Conversation> createState()=>_ConversationState();
}
class _ConversationState extends State<Conversation>{
  final input=TextEditingController();int wallpaper=0;
  static const wallpapers=[Color(0xfff3f5fa),Color(0xffedf6f3),Color(0xfffff2e8),Color(0xfff4eef9),Color(0xffeaf3fb)];
  String get wallpaperKey=>'wallpaper.${widget.chat['kind']}.${widget.chat['id']}';
  Future<void> loadWallpaper()async{final p=await SharedPreferences.getInstance();if(mounted)setState(()=>wallpaper=(p.getInt(wallpaperKey)??0).clamp(0,wallpapers.length-1));}
  Future<void> cycleWallpaper()async{setState(()=>wallpaper=(wallpaper+1)%wallpapers.length);final p=await SharedPreferences.getInstance();await p.setInt(wallpaperKey,wallpaper);}
List<Json> messages=[];Json? reply;String query='';bool pinned=false,more=false,busy=false,sending=false,dirty=false;String? error;Timer? timer;
  late final MessageRepository repository;late final void Function(dynamic) reconnect;late final void Function(dynamic) listener;final delivered=<int>{};final media=ChatMedia();
  String t(String a,String b)=>tr(widget.sah,a,b);
  String get path=>widget.api.path(widget.chat);
  @override void initState(){super.initState();repository=MessageRepository(widget.api);reconnect=(_)=>refresh();widget.socket.on('connect',reconnect);loadWallpaper();listener=(data){if(data is Map&&data['kind']==widget.chat['kind']&&data['target']==widget.chat['id'])refresh();};widget.socket.on('message_sync',listener);timer=Timer.periodic(const Duration(seconds:25),(_)=>refresh());restoreHistory();refresh();}
  @override void dispose(){timer?.cancel();widget.socket.off('message_sync',listener);widget.socket.off('connect',reconnect);unawaited(media.dispose());input.dispose();super.dispose();}
  Future<void> restoreHistory()async{try{final cached=await LocalHistory.read(widget.api,widget.user['id'] as int,widget.chat);if(mounted&&messages.isEmpty&&query.isEmpty&&!pinned&&cached.isNotEmpty)setState(()=>messages=cached);}catch(_){}}
  Future<void> refresh({bool older=false})async{
    if(!mounted)return;if(busy){dirty=true;return;}busy=true;final q=query,p=pinned,first=messages.isEmpty?null:messages.first['id'];
    try{
      final limit=older?40:(messages.length>40?messages.length.clamp(40,100).toInt():40);
      final page=await repository.rawPage(widget.chat,limit:limit,query:q,pinned:p,before:older?first as int?:null);
      if(!mounted||q!=query||p!=pinned){dirty=true;return;}
      final incoming=(page['messages'] as List).cast<Json>().map(SakhaMessage.fromJson).map((message)=>message.raw).toList();
      setState((){
        if(older){final existing=messages.map((m)=>m['id']).toSet();messages=[...incoming.where((m)=>!existing.contains(m['id'])),...messages];more=page['hasMore']==true;}
        else if(incoming.isNotEmpty&&messages.length>100){
          final cutoff=incoming.first['id'] as int;
          messages=[...messages.where((m)=>(m['id'] as int)<cutoff),...incoming];
        }else{messages=incoming;more=page['hasMore']==true;}
        error=null;
      });
      if(!older&&q.isEmpty&&!p)unawaited(LocalHistory.save(widget.api,widget.user['id'] as int,widget.chat,incoming).catchError((Object _){}));
      for(final m in incoming){final id=m['id'] as int;if(m['sender_id']!=widget.user['id']&&m['deleted_at']==null&&delivered.add(id)){
        unawaited(widget.api.call('$path/$id/receipt',method:'PUT',body:{'read':false}).then<void>((_){}).catchError((Object _){delivered.remove(id);}));
      }}
    }catch(e){if(e is ApiError&&(e.status==401||e.status==403||e.status==404)){await LocalHistory.remove(widget.api,widget.user['id'] as int,widget.chat);if(mounted)setState(()=>messages=[]);}if(mounted)setState(()=>error=e.toString());}
    finally{busy=false;if(dirty&&mounted){dirty=false;unawaited(refresh());}}
  }
  Future<void> act(Future<dynamic> Function() fn)async{try{await fn();await refresh();}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<void> attach(bool voice)async{
    if(sending)return;setState(()=>sending=true);
    try{final data=voice?await media.recordOrStop():await media.photo();if(!mounted)return;
      if(data!=null){await widget.api.call(path,method:'POST',body:{...data,if(reply!=null)'replyTo':reply!['id']});if(mounted)setState(()=>reply=null);await refresh();}
    }catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>sending=false);}
  }
  Future<void> send()async{
    final text=input.text.trim();if(sending||text.isEmpty)return;setState(()=>sending=true);
    try{await widget.api.call(path,method:'POST',body:{'text':text,if(reply!=null)'replyTo':reply!['id']});if(!mounted)return;input.clear();setState(()=>reply=null);await refresh();}
    catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>sending=false);}
  }
  Future<String?> ask(String title,[String value=''])async{
    String draft=value;return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(title),content:TextFormField(initialValue:value,onChanged:(v)=>draft=v),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('Отмена','Салҕаама'))),FilledButton(onPressed:()=>Navigator.pop(ctx,draft),child:const Text('OK'))]));
  }
  Future<void> menu(String choice,Json m)async{
    final item='$path/${m['id']}';
    switch(choice){
      case 'reply':setState(()=>reply=m);break;
      case 'edit':final value=await ask(t('Редактировать','Уларытар'),'${m['text']}');if(value!=null)await act(()=>widget.api.call(item,method:'PATCH',body:{'text':value}));break;
      case 'delete':final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Удалить сообщение?','Сурукта сотобут дуо?')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('Отмена','Салҕаама'))),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('Удалить','Сот')))]));if(yes==true)await act(()=>widget.api.call(item,method:'DELETE'));break;
      case 'pin':await act(()=>widget.api.call('$item/pin',method:'PUT',body:{'pinned':m['pinned']!=1}));break;
      case 'read':await act(()=>widget.api.call('$item/receipt',method:'PUT',body:{'read':true}));break;
      case 'forward':
        try{
          final list=[{'id':widget.user['id'],'kind':'direct','title':t('Избранное','Талыллыбыт')},...await widget.api.chats()];
          if(!mounted)return;
          final target=await showDialog<Json>(context:context,builder:(ctx)=>SimpleDialog(title:Text(t('Переслать','Ыыт')),children:[for(final c in list)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,c),child:Text('${c['title']}'))]));
          if(target!=null)await act(()=>widget.api.call(widget.api.path(target),method:'POST',body:{'forward':{'kind':widget.chat['kind'],'target':widget.chat['id'],'id':m['id']}}));
        }catch(e){if(mounted)setState(()=>error=e.toString());}break;
      default:await act(()=>widget.api.call('$item/reaction',method:'PUT',body:{'emoji':choice=='clear'?null:choice}));
    }
  }
  Widget bubble(Json m){
    final mine=m['sender_id']==widget.user['id'],deleted=m['deleted_at']!=null;
    final receipts=(m['receipts'] as List?)??[],reactions=(m['reactions'] as List?)??[];
    final scheme=Theme.of(context).colorScheme;
    return Align(alignment:mine?Alignment.centerRight:Alignment.centerLeft,child:AnimatedContainer(duration:const Duration(milliseconds:220),curve:Curves.easeOutCubic,margin:const EdgeInsets.symmetric(vertical:4,horizontal:8),padding:const EdgeInsets.all(11),constraints:const BoxConstraints(maxWidth:520),decoration:BoxDecoration(color:mine?scheme.primaryContainer:scheme.surfaceContainerHighest,borderRadius:BorderRadius.only(topLeft:const Radius.circular(20),topRight:const Radius.circular(20),bottomLeft:Radius.circular(mine?20:5),bottomRight:Radius.circular(mine?5:20)),boxShadow:[BoxShadow(color:scheme.shadow.withValues(alpha:.04),blurRadius:10,offset:const Offset(0,3))]),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      if(widget.chat['kind']=='group'&&!mine)Text('${m['sender_name']??''}',style:const TextStyle(fontWeight:FontWeight.bold)),
      if(m['pinned']==1)const Icon(Icons.push_pin,size:16),
      if(m['forwarded']==1)Text(t('Переслано','Ыытыллыбыт')),
      if(m['reply'] is Map)Text('↪ ${m['reply']['text']}'),
      if(!deleted&&(m['photo']??'')!='')photoPreview(m['photo'] as String),
      if(!deleted&&(m['voice']??'')!='')VoiceTile(data:m['voice'] as String,seconds:m['voice_duration'] as int? ?? 0),
      Text(deleted?t('Сообщение удалено','Сурук сотулунна'):'${m['text']??''}'),
      if(reactions.isNotEmpty)Wrap(spacing:4,children:[for(final r in reactions)Text('${r['emoji']} ${r['count']}')]),
      Row(mainAxisSize:MainAxisSize.min,children:[
        if(m['edited_at']!=null)const Icon(Icons.edit,size:14),
        if(mine&&!deleted)Icon(receipts.isNotEmpty?Icons.done_all:Icons.done,size:18,color:receipts.any((x)=>x['read_at']!=null)?scheme.primary:null),
        if(!deleted)PopupMenuButton<String>(onSelected:(v)=>menu(v,m),itemBuilder:(_)=>[
          PopupMenuItem(value:'reply',child:Text(t('Ответить','Хоруйдаа'))),PopupMenuItem(value:'forward',child:Text(t('Переслать','Ыыт'))),
          if(mine)PopupMenuItem(value:'edit',child:Text(t('Редактировать','Уларытар'))),if(mine)PopupMenuItem(value:'delete',child:Text(t('Удалить','Сот'))),
          PopupMenuItem(value:'pin',child:Text(m['pinned']==1?t('Открепить','Босхолоо'):t('Закрепить','Бигэргэт'))),
          if(!mine)PopupMenuItem(value:'read',child:Text(t('Отметить прочитанным','Аахтым'))),
          for(final e in ['👍','❤️','😂','🔥','😮','😢','🎉','👎'])PopupMenuItem(value:e,child:Text(e)),
          PopupMenuItem(value:'clear',child:Text(t('Убрать реакцию','Реакцияны сот')))
        ])
      ])
    ])));
  }
  Future<void> moderation(String action) async {
    try {
      final id=widget.chat['id'];
      if(action=='report'){
        final reason=await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(title:Text(t('Причина жалобы','Үҥсүү төрүөтэ')),children:[for(final item in ['spam','harassment','other'])SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,item),child:Text(item=='spam'?t('Спам','Спам'):item=='harassment'?t('Оскорбления','Кыһалҕа'):t('Другое','Атын')))]));
        if(reason==null)return;
        await widget.api.call('/api/reports',method:'POST',body:{'targetId':id,'reason':reason});
      }else{
        await widget.api.call('/api/blocks/$id',method:action=='block'?'PUT':'DELETE');
      }
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(t('Готово','Бэлэм'))));
    }catch(e){if(mounted)setState(()=>error=e.toString());}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text('${widget.chat['title']}'),actions:[
    if(widget.chat['kind']=='direct'&&widget.chat['id']!=widget.user['id'])IconButton(icon:const Icon(Icons.key),onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DevicePage(api:widget.api,sah:widget.sah,userId:widget.chat['id'] as int)))),
    if(widget.chat['kind']=='direct'&&widget.chat['id']!=widget.user['id'])PopupMenuButton<String>(onSelected:moderation,itemBuilder:(_)=>[PopupMenuItem(value:'block',child:Text(t('Заблокировать','Блоктаа'))),PopupMenuItem(value:'unblock',child:Text(t('Разблокировать','Блоктан таһаар'))),PopupMenuItem(value:'report',child:Text(t('Пожаловаться','Үҥсүү')))]),
    if(widget.chat['kind']=='group')IconButton(icon:const Icon(Icons.group),onPressed:()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>GroupPage(api:widget.api,userId:widget.user['id'] as int,sah:widget.sah,groupId:widget.chat['id'] as int)));refresh();}),
    IconButton(icon:const Icon(Icons.search),onPressed:()async{final q=await ask(t('Поиск','Көрдөө'),query);if(q!=null&&mounted){setState((){query=q;messages=[];more=false;});refresh();}}),
    IconButton(tooltip:t('Обои чата','Чат обоһо'),icon:const Icon(Icons.wallpaper_outlined),onPressed:cycleWallpaper),
    IconButton(icon:Icon(pinned?Icons.push_pin:Icons.push_pin_outlined),onPressed:(){setState((){pinned=!pinned;messages=[];more=false;});refresh();})
  ]),body:Container(color:Theme.of(context).brightness==Brightness.dark?Color.alphaBlend(wallpapers[wallpaper].withValues(alpha:.08),Theme.of(context).colorScheme.surface):wallpapers[wallpaper],child:Column(children:[
    if(query.isNotEmpty||pinned)ListTile(title:Text(pinned?t('Закреплённые','Бигэргэтиллибит'):query),trailing:IconButton(icon:const Icon(Icons.close),onPressed:(){setState((){query='';pinned=false;messages=[];more=false;});refresh();})),
    if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!)),
    Expanded(child:ListView.builder(reverse:true,padding:const EdgeInsets.all(12),itemCount:messages.length+(more?1:0),itemBuilder:(context,index){if(index==messages.length)return TextButton(onPressed:()=>refresh(older:true),child:Text(t('Старые сообщения','Былыргы суруктар')));final message=messages[messages.length-1-index];return KeyedSubtree(key:ValueKey(message['id']),child:bubble(message));})),
    if(reply!=null)ListTile(title:Text('↪ ${reply!['text']}'),trailing:IconButton(icon:const Icon(Icons.close),onPressed:()=>setState(()=>reply=null))),
    SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(8),child:Row(children:[IconButton(onPressed:sending||media.recording?null:()=>attach(false),icon:const Icon(Icons.image_outlined)),IconButton(onPressed:sending?null:()=>attach(true),icon:Icon(media.recording?Icons.stop_circle:Icons.mic_none),tooltip:media.recording?'Stop & send':'Record voice'),Expanded(child:TextField(controller:input,minLines:1,maxLines:4,decoration:InputDecoration(hintText:t('Сообщение','Сурук')))),IconButton(onPressed:sending||media.recording?null:send,icon:const Icon(Icons.send))])))
  ])));
}
