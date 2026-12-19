part of '../../mobile.dart';

class GroupPage extends StatefulWidget{
  const GroupPage({super.key,required this.api,required this.userId,required this.sah,this.groupId});
  final Api api;final int userId;final bool sah;final int? groupId;
  @override State<GroupPage> createState()=>_GroupPageState();
}
class _GroupPageState extends State<GroupPage>{
  final name=TextEditingController(),search=TextEditingController();final selected=<int,Json>{};List<Json> found=[],members=[];int? creator;String? error;bool busy=false;
  String t(String a,String b)=>loc(widget.sah,a,b);
  String get path=>'/api/groups/${widget.groupId}';
  @override void initState(){super.initState();if(widget.groupId!=null)load();}
  Future<void> load()async{try{final g=await GroupRepository(widget.api).detail(widget.groupId!);if(mounted)setState((){creator=g['creatorId'] as int;members=(g['members'] as List).cast<Json>();name.text=g['name'] as String;});}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<void> run(Future<dynamic> Function() fn,{bool close=false})async{if(busy)return;setState(()=>busy=true);try{await fn();if(!mounted)return;if(close){Navigator.pop(context);}else{await load();}}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
  Future<void> find()async{try{final q=search.text.trim();final r=q.length>=3?(await UserRepository(widget.api).search(q)).map((u)=><String,dynamic>{'id':u.id,'kind':'direct','title':u.displayName}).toList():await widget.api.chats();if(mounted)setState(()=>found=r.where((x)=>x['kind']=='direct'&&x['id']!=widget.userId&&!members.any((m)=>m['id']==x['id'])).toList());}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<bool> confirm()async=>await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Подтвердить действие?','Бигэргэтэҕин дуо?')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('Отмена','Салҕаама'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('OK'))]))==true;
  @override void dispose(){name.dispose();search.dispose();super.dispose();}
  @override Widget build(BuildContext context){final create=widget.groupId==null,owner=creator==widget.userId;return Scaffold(appBar:AppBar(title:Text(create?t('Новая группа','Саҥа бөлөх'):name.text)),body:ListView(padding:const EdgeInsets.all(16),children:[
    if(error!=null)Text(error!),if(busy)const LinearProgressIndicator(),
    TextField(controller:name,readOnly:!create&&!owner,maxLength:40,decoration:InputDecoration(labelText:t('Название','Аата'))),
    if(!create&&owner)TextButton(onPressed:busy?null:()=>run(()=>widget.api.call(path,method:'PATCH',body:{'name':name.text})),child:Text(t('Переименовать','Аатын уларыт'))),
    if(create||owner)...[
      TextField(controller:search,decoration:InputDecoration(labelText:t('Логин участника','Кыттааччы аата'),suffixIcon:IconButton(onPressed:()=>find(),icon:const Icon(Icons.search))),onSubmitted:(_)=>find()),
      for(final u in found)ListTile(title:Text('${u['title']}'),trailing:create?Checkbox(value:selected.containsKey(u['id']),onChanged:(v)=>setState((){if(v==true){selected[u['id'] as int]=u;}else{selected.remove(u['id']);}})):IconButton(onPressed:busy?null:()=>run(()=>widget.api.call('$path/members',method:'POST',body:{'userId':u['id']})),icon:const Icon(Icons.person_add))),
    ],
    if(create)...[for(final u in selected.values)Chip(label:Text('${u['title']}'),onDeleted:()=>setState(()=>selected.remove(u['id']))),FilledButton(onPressed:busy||selected.isEmpty?null:()=>run(()=>widget.api.call('/api/groups',method:'POST',body:{'name':name.text,'memberIds':selected.keys.toList()}),close:true),child:Text(t('Создать группу','Бөлөх оҥор')))]
    else...[
      for(final m in members)ListTile(title:Text('${m['displayName']}'),subtitle:Text('@${m['username']}'),trailing:owner&&m['id']!=creator?IconButton(icon:const Icon(Icons.person_remove),onPressed:()async{if(await confirm())run(()=>widget.api.call('$path/members/${m['id']}',method:'DELETE'));}):null),
      if(creator!=null)TextButton(onPressed:busy?null:()async{if(await confirm())run(()=>widget.api.call(owner?path:'$path/members/${widget.userId}',method:'DELETE'),close:true);},child:Text(owner?t('Удалить группу','Бөлөҕү сот'):t('Покинуть группу','Бөлөхтөн тахыс')))
    ]
  ]));}
}
