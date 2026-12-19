part of '../../mobile.dart';

class PrivacyPage extends StatefulWidget {
 const PrivacyPage({super.key,required this.api,required this.sah});
 final Api api;final bool sah;
 @override State<PrivacyPage> createState()=>_PrivacyPageState();
}
class _PrivacyPageState extends State<PrivacyPage>{
 Json? settings;List<Json> sessions=[],blocks=[];bool busy=false,cache=false;String? error;
 String t(String ru,String sa)=>loc(widget.sah,ru,sa);
 @override void initState(){super.initState();load();}
 Future<void> load()async{
  if(mounted)setState(()=>busy=true);
  try{final r=await Future.wait([widget.api.call('/api/privacy'),widget.api.call('/api/sessions'),widget.api.call('/api/blocks'),LocalHistory.enabled()]);
   if(mounted)setState((){settings=r[0] as Json;sessions=(r[1] as List).cast<Json>();blocks=(r[2] as List).cast<Json>();cache=r[3] as bool;error=null;});
  }catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> change(String key,bool value)async{
  if(busy||settings==null)return;setState(()=>busy=true);
  try{final next={...settings!,key:value};await widget.api.call('/api/privacy',method:'PUT',body:next);if(mounted)setState(()=>settings=next);}
  catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> remove(String path)async{
  if(busy)return;
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Подтвердить действие','Дьайыыны бигэргэт')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('Отмена','Салҕаама'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('Подтвердить','Бигэргэт')))]));
  if(ok!=true||!mounted)return;setState(()=>busy=true);
  try{await widget.api.call(path,method:'DELETE');await load();}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('Конфиденциальность и безопасность','Кистэл уонна көмүскэл')),actions:[IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(16),children:[
 if(busy)const LinearProgressIndicator(),if(error!=null)Text(error!),
 if(settings!=null)...[
 SwitchListTile(title:Text(t('Показывать информацию профиля','Профиль туһунан көрдөр')),value:settings!['profile_visible']==true,onChanged:busy?null:(v)=>change('profile_visible',v)),
 SwitchListTile(title:Text(t('Показывать сетевой статус','Ситимҥэ бааргын көрдөр')),value:settings!['presence_visible']==true,onChanged:busy?null:(v)=>change('presence_visible',v)),
 SwitchListTile(title:Text(t('Сообщения от незнакомых','Билбэт дьонтон сурук')),value:settings!['allow_new_messages']==true,onChanged:busy?null:(v)=>change('allow_new_messages',v)),
 ],
 SwitchListTile(title:Text(t('Зашифрованная локальная история','Шифрдаммыт суруктар')),value:cache,onChanged:busy?null:(v)async{try{await LocalHistory.setEnabled(v);if(mounted)setState(()=>cache=v);}catch(e){if(mounted)setState(()=>error=e.toString());}}),
 ListTile(leading:const Icon(Icons.key),title:Text(t('Ключи устройств','Тэрил күлүүстэрэ')),onTap:()async{try{final me=await widget.api.call('/api/me') as Json;if(mounted)await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DevicePage(api:widget.api,sah:widget.sah,userId:me['id'] as int)));}catch(e){if(mounted)setState(()=>error=e.toString());}}),
 const Divider(),Text(t('Активные сессии','Үлэлиир сессиялар'),style:Theme.of(context).textTheme.titleMedium),
 for(final session in sessions)ListTile(leading:const Icon(Icons.devices),title:Text(session['current']==true?t('Текущая сессия','Билиҥҥи сессия'):t('Другая сессия','Атын сессия')),subtitle:Text('${session['createdAt']}'),trailing:session['current']==true?null:IconButton(onPressed:busy?null:()=>remove('/api/sessions/${session['id']}'),icon:const Icon(Icons.logout))),
 const Divider(),Text(t('Заблокированные пользователи','Блоктаммыт дьон'),style:Theme.of(context).textTheme.titleMedium),
 for(final block in blocks)ListTile(title:Text('${block['display_name']??block['target_id']}'),subtitle:Text('${block['username']??''}'),trailing:TextButton(onPressed:busy?null:()=>remove('/api/blocks/${block['target_id']}'),child:Text(t('Разблокировать','Блоктан таһаар')))),
 ]));
}

