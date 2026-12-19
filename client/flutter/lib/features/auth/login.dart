part of '../../main.dart';

class Login extends StatefulWidget{
  const Login({super.key,required this.sah,required this.toggle,required this.theme,required this.palette});
  final bool sah;final VoidCallback toggle,theme,palette;
  @override State<Login> createState()=>_LoginState();
}
class _LoginState extends State<Login>{
  final host=TextEditingController(text:const String.fromEnvironment('SAKHACHAT_URL'));
  final login=TextEditingController(),pass=TextEditingController(),name=TextEditingController();
  Api? api;Json? user;bool register=false,busy=false,remember=false;String? error;
  final storage=const FlutterSecureStorage();
  @override void initState(){super.initState();restore();}
  Future<void> restore() async {
    Api? pending;
    try{final raw=await storage.read(key:'session');if(raw==null||!mounted||busy||user!=null)return;
      final saved=jsonDecode(raw) as Json;final uri=Uri.parse(saved['origin'] as String);
      if(uri.scheme!='https'||uri.host.isEmpty||uri.userInfo.isNotEmpty||uri.origin!=saved['origin'])return;
      setState(()=>busy=true);pending=Api(uri.origin)..token=saved['token'] as String;
      final profile=await pending.call('/api/me') as Json;
      if(!mounted){pending.client.close();return;}
      setState((){api=pending;user=profile;remember=true;host.text=uri.origin;});
      unawaited(DeviceIdentity.register(pending,profile['id'] as int).then<void>((_){}).catchError((Object _){}));
    }catch(e){pending?.client.close();if(e is ApiError&&e.status==401){try{await storage.delete(key:'session');}catch(_){}}}
    finally{if(mounted&&pending!=null)setState(()=>busy=false);}
  }
  String t(String a,String b)=>tr(widget.sah,a,b);
  Future<void> submit()async{
    if(busy)return;setState((){busy=true;error=null;});Api? pending;
    try{
      final u=Uri.tryParse(host.text.trim());
      if(u==null||u.host.isEmpty||u.userInfo.isNotEmpty||u.hasQuery||u.hasFragment||(u.path.isNotEmpty&&u.path!='/')||(u.scheme!='https'&&!(kDebugMode&&u.scheme=='http'&&['localhost','127.0.0.1','10.0.2.2'].contains(u.host))))throw Exception('HTTPS URL required');
      pending=Api(u.origin);final data=await pending.signIn(login.text.trim(),pass.text,register?name.text.trim():null);
      if(!mounted){pending.client.close();return;}
      if(remember&&u.scheme=='https'){await storage.write(key:'session',value:jsonEncode({'origin':u.origin,'token':pending.token}));}else{await storage.delete(key:'session');}
      if(!mounted){pending.client.close();return;}setState((){api=pending;user=data;});pass.clear();
      unawaited(DeviceIdentity.register(pending,data['id'] as int).then<void>((_){}).catchError((Object _){}));
    }catch(e){pending?.client.close();if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> logout()async{
    try{await api!.call('/api/logout',method:'POST');}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));return;}
    try{await LocalHistory.clear();await storage.delete(key:'session');}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    api?.client.close();if(mounted)setState((){api=null;user=null;});
  }
  @override void dispose(){for(final c in [host,login,pass,name]){c.dispose();}api?.client.close();super.dispose();}
  @override Widget build(BuildContext context){
    if(user!=null)return Chats(api:api!,user:user!,sah:widget.sah,toggle:widget.toggle,theme:widget.theme,palette:widget.palette,logout:logout);
    return Scaffold(body:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Theme.of(context).colorScheme.primary.withValues(alpha:.12),Theme.of(context).colorScheme.surface,Theme.of(context).colorScheme.tertiary.withValues(alpha:.08)])),child:SafeArea(child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:460),child:Card(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(28)),child:Padding(padding:const EdgeInsets.all(24),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(mainAxisAlignment:MainAxisAlignment.end,children:[TextButton(onPressed:widget.toggle,child:Text(widget.sah?'RU':'SAH')),IconButton(onPressed:widget.theme,icon:const Icon(Icons.dark_mode_outlined)),IconButton(onPressed:widget.palette,icon:const Icon(Icons.palette_outlined))]),
      Icon(Icons.forum_rounded,size:64,color:Theme.of(context).colorScheme.primary),const SizedBox(height:8),const Center(child:Text('SakhaChat',style:TextStyle(fontSize:32,fontWeight:FontWeight.bold,letterSpacing:-1))),
      const Center(child:Text('Кэпсэтиэх, доҕоттор!')),const SizedBox(height:24),
      TextField(controller:host,keyboardType:TextInputType.url,decoration:InputDecoration(labelText:t('Адрес сервера','Сиэрбэр аадырыһа'),hintText:'https://...')),
      TextField(controller:login,decoration:InputDecoration(labelText:t('Логин','Киирии аата'))),
      if(register)TextField(controller:name,decoration:InputDecoration(labelText:t('Имя','Аат'))),
      TextField(controller:pass,obscureText:true,decoration:InputDecoration(labelText:t('Пароль','Кистэл')),onSubmitted:(_)=>submit()),
      SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(t('Запомнить вход','Киириини долоҕур')),value:remember,onChanged:busy?null:(v)=>setState(()=>remember=v)),
      const SizedBox(height:20),FilledButton(onPressed:busy?null:submit,child:Text(busy?'…':register?t('Создать аккаунт','Аккаунт оҥор'):t('Войти','Киир'))),
      TextButton(onPressed:busy?null:()=>setState(()=>register=!register),child:Text(register?t('Вход','Киирии'):t('Регистрация','Бэлиэтэнии'))),
      if(error!=null)Text(error!),
    ])))))))));
  }
}
