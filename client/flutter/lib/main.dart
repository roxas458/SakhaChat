import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import 'api.dart';

void main()=>runApp(const SakhaApp());
String tr(bool sah,String ru,String sa)=>sah?sa:ru;
class SakhaApp extends StatefulWidget{
  const SakhaApp({super.key});
  @override State<SakhaApp> createState()=>_SakhaAppState();
}
class _SakhaAppState extends State<SakhaApp>{
  bool sah=false;
  @override Widget build(BuildContext context)=>MaterialApp(title:'SakhaChat',debugShowCheckedModeBanner:false,
    theme:ThemeData(colorSchemeSeed:const Color(0xff667eea),useMaterial3:true),
    darkTheme:ThemeData(colorSchemeSeed:const Color(0xff667eea),brightness:Brightness.dark,useMaterial3:true),
    home:Login(sah:sah,toggle:()=>setState(()=>sah=!sah)));
}
class Login extends StatefulWidget{
  const Login({super.key,required this.sah,required this.toggle});
  final bool sah;final VoidCallback toggle;
  @override State<Login> createState()=>_LoginState();
}
class _LoginState extends State<Login>{
  final host=TextEditingController(text:const String.fromEnvironment('SAKHACHAT_URL'));
  final login=TextEditingController(),pass=TextEditingController(),name=TextEditingController();
  Api? api;Json? user;bool register=false,busy=false;String? error;
  String t(String a,String b)=>tr(widget.sah,a,b);
  Future<void> submit()async{
    if(busy)return;setState((){busy=true;error=null;});Api? pending;
    try{
      final u=Uri.tryParse(host.text.trim());
      if(u==null||u.host.isEmpty||u.userInfo.isNotEmpty||u.hasQuery||u.hasFragment||(u.path.isNotEmpty&&u.path!='/')||(u.scheme!='https'&&!(kDebugMode&&u.scheme=='http'&&['localhost','127.0.0.1','10.0.2.2'].contains(u.host))))throw Exception('HTTPS URL required');
      pending=Api(u.origin);final data=await pending.signIn(login.text.trim(),pass.text,register?name.text.trim():null);
      if(!mounted){pending.client.close();return;}
      setState((){api=pending;user=data;});pass.clear();
    }catch(e){pending?.client.close();if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> logout()async{
    try{await api!.call('/api/logout',method:'POST');}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));return;}
    api?.client.close();if(mounted)setState((){api=null;user=null;});
  }
  @override void dispose(){for(final c in [host,login,pass,name]){c.dispose();}api?.client.close();super.dispose();}
  @override Widget build(BuildContext context){
    if(user!=null)return Chats(api:api!,user:user!,sah:widget.sah,toggle:widget.toggle,logout:logout);
    return Scaffold(appBar:AppBar(actions:[TextButton(onPressed:widget.toggle,child:Text(widget.sah?'RU':'SAH'))]),
    body:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:440),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Icon(Icons.forum_rounded,size:64),const Center(child:Text('SakhaChat',style:TextStyle(fontSize:32,fontWeight:FontWeight.bold))),
      const Center(child:Text('Кэпсэтиэх, доҕоттор!')),const SizedBox(height:24),
      TextField(controller:host,keyboardType:TextInputType.url,decoration:InputDecoration(labelText:t('Адрес сервера','Сиэрбэр аадырыһа'),hintText:'https://...')),
      TextField(controller:login,decoration:InputDecoration(labelText:t('Логин','Киирии аата'))),
      if(register)TextField(controller:name,decoration:InputDecoration(labelText:t('Имя','Аат'))),
      TextField(controller:pass,obscureText:true,decoration:InputDecoration(labelText:t('Пароль','Кистэл')),onSubmitted:(_)=>submit()),
      const SizedBox(height:20),FilledButton(onPressed:busy?null:submit,child:Text(busy?'…':register?t('Создать аккаунт','Аккаунт оҥор'):t('Войти','Киир'))),
      TextButton(onPressed:busy?null:()=>setState(()=>register=!register),child:Text(register?t('Вход','Киирии'):t('Регистрация','Бэлиэтэнии'))),
      if(error!=null)Text(error!),
    ])))));
  }
}
class Chats extends StatefulWidget{
  const Chats({super.key,required this.api,required this.user,required this.sah,required this.toggle,required this.logout});
  final Api api;final Json user;final bool sah;final VoidCallback toggle;final Future<void> Function() logout;
  @override State<Chats> createState()=>_ChatsState();
}
class _ChatsState extends State<Chats>{
  List<Json> chats=[];String? error;Timer? timer;late sio.Socket socket;final search=TextEditingController();int sequence=0;
  Json get saved=>{'id':widget.user['id'],'kind':'direct','title':tr(widget.sah,'Избранное','Талыллыбыт')};
  @override void initState(){super.initState();socket=sio.io(widget.api.origin,sio.OptionBuilder().setTransports(['websocket']).setAuth({'token':widget.api.token}).disableAutoConnect().build());socket.on('message_sync',(_)=>refresh());socket.onConnect((_)=>refresh());socket.connect();refresh();timer=Timer.periodic(const Duration(seconds:15),(_)=>refresh());}
  Future<void> refresh()async{
    if(!mounted)return;final n=++sequence;
    try{final result=await widget.api.chats(search.text.trim());if(mounted&&n==sequence)setState((){chats=result;error=null;});}
    catch(e){if(mounted&&n==sequence)setState(()=>error=e.toString());}
  }
  @override void dispose(){timer?.cancel();socket.dispose();search.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('SakhaChat'),actions:[TextButton(onPressed:widget.toggle,child:Text(widget.sah?'RU':'SAH')),IconButton(onPressed:widget.logout,icon:const Icon(Icons.logout))]),
    body:Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:TextField(controller:search,onChanged:(_)=>refresh(),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr(widget.sah,'Поиск по логину','Аатынан көрдөө')))),
      if(error!=null)Text(error!),
      Expanded(child:RefreshIndicator(onRefresh:refresh,child:ListView(children:[for(final c in [if(search.text.trim().length<3)saved,...chats])ListTile(
        leading:CircleAvatar(child:Icon(c['kind']=='group'?Icons.group:Icons.person)),title:Text('${c['title']}'),
        onTap:()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Conversation(api:widget.api,user:widget.user,chat:c,socket:socket,sah:widget.sah)));refresh();})])))
    ]));
}
class Conversation extends StatefulWidget{
  const Conversation({super.key,required this.api,required this.user,required this.chat,required this.socket,required this.sah});
  final Api api;final Json user,chat;final sio.Socket socket;final bool sah;
  @override State<Conversation> createState()=>_ConversationState();
}
class _ConversationState extends State<Conversation>{
  final input=TextEditingController();List<Json> messages=[];Json? reply;String query='';bool pinned=false,more=false,busy=false,sending=false,dirty=false;String? error;Timer? timer;
  late final void Function(dynamic) listener;final delivered=<int>{};
  String t(String a,String b)=>tr(widget.sah,a,b);
  String get path=>widget.api.path(widget.chat);
  @override void initState(){super.initState();listener=(data){if(data is Map&&data['kind']==widget.chat['kind']&&data['target']==widget.chat['id'])refresh();};widget.socket.on('message_sync',listener);timer=Timer.periodic(const Duration(seconds:12),(_)=>refresh());refresh();}
  @override void dispose(){timer?.cancel();widget.socket.off('message_sync',listener);input.dispose();super.dispose();}
  Future<void> refresh({bool older=false})async{
    if(!mounted)return;if(busy){dirty=true;return;}busy=true;final q=query,p=pinned,first=messages.isEmpty?null:messages.first['id'];
    try{
      final limit=older?40:(messages.length>40?messages.length.clamp(40,100).toInt():40);
      final page=await widget.api.call(path,query:{'limit':'$limit',if(q.isNotEmpty)'q':q,if(p)'pinned':'1',if(older&&first!=null)'before':'$first'}) as Json;
      if(!mounted||q!=query||p!=pinned){dirty=true;return;}
      final incoming=(page['messages'] as List).cast<Json>();
      setState((){
        if(older){messages=[...incoming,...messages];more=page['hasMore']==true;}
        else if(incoming.isNotEmpty&&messages.length>100){
          final cutoff=incoming.first['id'] as int;
          messages=[...messages.where((m)=>(m['id'] as int)<cutoff),...incoming];
        }else{messages=incoming;more=page['hasMore']==true;}
        error=null;
      });
      for(final m in incoming){final id=m['id'] as int;if(m['sender_id']!=widget.user['id']&&m['deleted_at']==null&&delivered.add(id)){
        unawaited(widget.api.call('$path/$id/receipt',method:'PUT',body:{'read':false}).then<void>((_){}).catchError((Object _){delivered.remove(id);}));
      }}
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{busy=false;if(dirty&&mounted){dirty=false;unawaited(refresh());}}
  }
  Future<void> act(Future<dynamic> Function() fn)async{try{await fn();await refresh();}catch(e){if(mounted)setState(()=>error=e.toString());}}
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
    return Align(alignment:mine?Alignment.centerRight:Alignment.centerLeft,child:Card(color:mine?scheme.primaryContainer:scheme.surfaceContainerHighest,child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:500),child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      if(widget.chat['kind']=='group'&&!mine)Text('${m['sender_name']??''}',style:const TextStyle(fontWeight:FontWeight.bold)),
      if(m['pinned']==1)const Icon(Icons.push_pin,size:16),
      if(m['forwarded']==1)Text(t('Переслано','Ыытыллыбыт')),
      if(m['reply'] is Map)Text('↪ ${m['reply']['text']}'),
      if(!deleted&&(m['photo']??'')!='')Text(t('Фотография','Хаартыска')),
      if(!deleted&&(m['voice']??'')!='')Text(t('Голосовое','Куолас сурук')),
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
    ])))));
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text('${widget.chat['title']}'),actions:[
    IconButton(icon:const Icon(Icons.search),onPressed:()async{final q=await ask(t('Поиск','Көрдөө'),query);if(q!=null&&mounted){setState((){query=q;messages=[];more=false;});refresh();}}),
    IconButton(icon:Icon(pinned?Icons.push_pin:Icons.push_pin_outlined),onPressed:(){setState((){pinned=!pinned;messages=[];more=false;});refresh();})
  ]),body:Column(children:[
    if(query.isNotEmpty||pinned)ListTile(title:Text(pinned?t('Закреплённые','Бигэргэтиллибит'):query),trailing:IconButton(icon:const Icon(Icons.close),onPressed:(){setState((){query='';pinned=false;messages=[];more=false;});refresh();})),
    if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!)),
    Expanded(child:ListView(reverse:true,padding:const EdgeInsets.all(12),children:[for(final m in messages.reversed)bubble(m),if(more)TextButton(onPressed:()=>refresh(older:true),child:Text(t('Старые сообщения','Былыргы суруктар')))])),
    if(reply!=null)ListTile(title:Text('↪ ${reply!['text']}'),trailing:IconButton(icon:const Icon(Icons.close),onPressed:()=>setState(()=>reply=null))),
    SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(8),child:Row(children:[Expanded(child:TextField(controller:input,minLines:1,maxLines:4,decoration:InputDecoration(hintText:t('Сообщение','Сурук')))),IconButton(onPressed:sending?null:send,icon:const Icon(Icons.send))])))
  ]));
}
