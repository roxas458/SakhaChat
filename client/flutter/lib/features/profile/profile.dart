part of '../../mobile.dart';

class ProfilePage extends StatefulWidget{
  const ProfilePage({super.key,required this.api,required this.sah,required this.theme,required this.palette});
  final Api api;final bool sah;final VoidCallback theme,palette;
  @override State<ProfilePage> createState()=>_ProfilePageState();
}
class _ProfilePageState extends State<ProfilePage>{
  final name=TextEditingController(),bio=TextEditingController(),status=TextEditingController(),old=TextEditingController(),password=TextEditingController();
  String? avatar,error;bool ready=false,busy=false,cache=false;
  String t(String a,String b)=>loc(widget.sah,a,b);
  @override void initState(){super.initState();load();}
  Future<void> load()async{try{final p=await widget.api.call('/api/me') as Json;final c=await LocalHistory.enabled();if(!mounted)return;name.text=p['displayName'] as String;bio.text=p['bio'] as String;status.text=p['status'] as String;setState((){avatar=p['avatar'] as String;ready=true;cache=c;});}catch(e){if(mounted)setState(()=>error=e.toString());}}
  Future<void> save()async{if(busy)return;setState(()=>busy=true);try{await widget.api.call('/api/profile',method:'POST',body:{'displayName':name.text,'bio':bio.text,'status':status.text,'avatar':avatar??'',if(password.text.isNotEmpty)'currentPassword':old.text,if(password.text.isNotEmpty)'newPassword':password.text});old.clear();password.clear();if(mounted)Navigator.pop(context);}catch(e){if(mounted)setState(()=>error=e.toString());}finally{if(mounted)setState(()=>busy=false);}}
  @override void dispose(){for(final c in [name,bio,status,old,password]){c.dispose();}super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('Профиль и настройки','Профиль уонна туруоруулар'))),body:ListView(padding:const EdgeInsets.all(20),children:[
    if(error!=null)Text(error!),if(!ready)const LinearProgressIndicator(),
    if(ready)...[
      if((avatar??'').isNotEmpty)Center(child:photoPreview(avatar!)),
      Wrap(children:[TextButton(onPressed:busy?null:()async{try{final x=await pickPhoto(avatar:true);if(x!=null&&mounted)setState(()=>avatar=x);}catch(e){if(mounted)setState(()=>error=e.toString());}},child:Text(t('Выбрать аватар','Хаартыска тал'))),TextButton(onPressed:()=>setState(()=>avatar=''),child:Text(t('Удалить','Сот')))]),
      TextField(controller:name,maxLength:40,decoration:InputDecoration(labelText:t('Имя','Аат'))),
      TextField(controller:bio,maxLength:150,decoration:InputDecoration(labelText:t('О себе','Бэйэҥ тускунан'))),
      TextField(controller:status,maxLength:30,decoration:InputDecoration(labelText:t('Статус','Статус'))),
      TextField(controller:old,obscureText:true,decoration:InputDecoration(labelText:t('Текущий пароль','Билиҥҥи кистэл'))),
      TextField(controller:password,obscureText:true,decoration:InputDecoration(labelText:t('Новый пароль','Саҥа кистэл'))),
      FilledButton(onPressed:busy?null:save,child:Text(t('Сохранить','Бигэргэт'))),
      ListTile(leading:const Icon(Icons.security),title:Text(t('Конфиденциальность и безопасность','Кистэл уонна көмүскэл')),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>PrivacyPage(api:widget.api,sah:widget.sah)))),
      ListTile(leading:const Icon(Icons.dark_mode_outlined),title:Text(t('Светлая / тёмная тема','Сырдык / хараҥа тиэмэ')),onTap:widget.theme),
      ListTile(leading:const Icon(Icons.palette_outlined),title:Text(t('Цветовая схема','Өҥө')),subtitle:Text(t('Изменить цвет приложения','Аппликация өҥүн уларыт')),onTap:widget.palette),
      SwitchListTile(title:Text(t('Локальный кэш текста (24 ч)','Суруктары тутуу (24 с.)')),subtitle:Text(t('Шифруется на устройстве; без медиа','Тэрилгэ шифрданар')),value:cache,onChanged:(v)async{try{await LocalHistory.setEnabled(v);if(mounted)setState(()=>cache=v);}catch(e){if(mounted)setState(()=>error=e.toString());}}),
    ]
  ]));
}
