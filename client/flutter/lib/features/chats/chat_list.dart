part of '../../main.dart';


class Chats extends StatefulWidget{
  const Chats({super.key,required this.api,required this.user,required this.sah,required this.toggle,required this.theme,required this.palette,required this.logout});
  final Api api;final Json user;final bool sah;final VoidCallback toggle,theme,palette;final Future<void> Function() logout;
  @override State<Chats> createState()=>_ChatsState();
}
class _ChatsState extends State<Chats>{
  final events=AppEventBus();late final AppState appState;Timer? syncDebounce;List<ChatSummary> chats=[];late final ChatRepository chatRepository;String? error;Timer? timer;late RealtimeRuntime realtime; sio.Socket get socket=>realtime.socket;final search=TextEditingController();int sequence=0; Json? selectedChat; Timer? debounce;
  Json get saved=>{'id':widget.user['id'],'kind':'direct','title':tr(widget.sah,'Избранное','Талыллыбыт')};
  @override void initState(){super.initState();appState=AppState(events);chatRepository=ChatRepository(widget.api);realtime=RealtimeRuntime(widget.api);socket.on('message_sync',(_)=>scheduleSync());socket.on('group_sync',(_)=>scheduleSync());socket.onConnect((_){appState.setConnected(true);refresh();});socket.onDisconnect((_){appState.setConnected(false);});socket.connect();refresh();timer=Timer.periodic(const Duration(seconds:60),(_)=>refresh());}
  void scheduleSync(){syncDebounce?.cancel();syncDebounce=Timer(const Duration(milliseconds:250),refresh);}
  Future<void> refresh()async{
    if(!mounted)return;final n=++sequence;
    try{final result=await chatRepository.list(search.text.trim());if(mounted&&n==sequence)setState((){chats=result;error=null;});}
    catch(e){if(mounted&&n==sequence)setState(()=>error=e.toString());}
  }
  @override void dispose(){timer?.cancel();debounce?.cancel();syncDebounce?.cancel();realtime.close();appState.dispose();unawaited(events.dispose());search.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('SakhaChat'),actions:[TextButton(onPressed:widget.toggle,child:Text(widget.sah?'RU':'SAH')),IconButton(onPressed:()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProfilePage(api:widget.api,sah:widget.sah,theme:widget.theme,palette:widget.palette)));refresh();},icon:const Icon(Icons.settings)),IconButton(onPressed:widget.logout,icon:const Icon(Icons.logout))]),
    floatingActionButton:FloatingActionButton(onPressed:()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>GroupPage(api:widget.api,userId:widget.user['id'] as int,sah:widget.sah)));refresh();},child:const Icon(Icons.group_add)),
    body:LayoutBuilder(builder:(context, constraints){final wide=constraints.maxWidth>=850;final list=Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:TextField(controller:search,onChanged:(_){debounce?.cancel();debounce=Timer(const Duration(milliseconds:300),refresh);},decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr(widget.sah,'Поиск по логину','Аатынан көрдөө')))),
      if(error!=null)Text(error!),
      Expanded(child:RefreshIndicator(onRefresh:refresh,child:ListView(children:[for(final c in [if(search.text.trim().length<3)saved,...chats.map((x)=>{'id':x.id,'kind':x.kind,'title':x.title})])ListTile(
        leading:CircleAvatar(child:Icon(c['kind']=='group'?Icons.group:Icons.person)),title:Text('${c['title']}'),
        selected:wide&&selectedChat?['id']==c['id']&&selectedChat?['kind']==c['kind'],onTap:()async{if(wide){setState(()=>selectedChat=c);return;}await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Conversation(api:widget.api,user:widget.user,chat:c,socket:socket,sah:widget.sah)));refresh();})])))
    ]);return wide?Row(children:[SizedBox(width:340,child:list),const VerticalDivider(width:1),Expanded(child:selectedChat==null?Center(child:Text(tr(widget.sah,'Выберите чат','Чаты тал'))):Conversation(key:ValueKey('${selectedChat!['kind']}:${selectedChat!['id']}'),api:widget.api,user:widget.user,chat:selectedChat!,socket:socket,sah:widget.sah))]):list;}));
}
