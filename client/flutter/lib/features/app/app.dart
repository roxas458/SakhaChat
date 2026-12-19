part of '../../main.dart';

void main()=>runApp(const SakhaApp());
String tr(bool sah,String ru,String sa)=>localize(sah,ru,sa);
class SakhaApp extends StatefulWidget{
  const SakhaApp({super.key});
  @override State<SakhaApp> createState()=>_SakhaAppState();
}
class _SakhaAppState extends State<SakhaApp>{
  bool sah=false; ThemeMode mode=ThemeMode.system; int palette=0;
  static const colors=[Color(0xff5865d8),Color(0xff168b83),Color(0xffc05c83),Color(0xffbd7b32),Color(0xff547caa)];
  @override void initState(){super.initState();_load();}
  Future<void> _load()async{final p=await SharedPreferences.getInstance();if(!mounted)return;setState((){mode=ThemeMode.values[(p.getInt('theme.mode')??0).clamp(0,2)];palette=(p.getInt('theme.palette')??0).clamp(0,colors.length-1);});}
  Future<void> setMode()async{setState(()=>mode=mode==ThemeMode.dark?ThemeMode.light:ThemeMode.dark);final p=await SharedPreferences.getInstance();await p.setInt('theme.mode',mode.index);}
  Future<void> setPalette()async{setState(()=>palette=(palette+1)%colors.length);final p=await SharedPreferences.getInstance();await p.setInt('theme.palette',palette);}
  @override Widget build(BuildContext context){final seed=colors[palette];return MaterialApp(title:'SakhaChat',debugShowCheckedModeBanner:false,
    theme:ThemeData(colorSchemeSeed:seed,useMaterial3:true,scaffoldBackgroundColor:const Color(0xfff6f7fb)),
    darkTheme:ThemeData(colorSchemeSeed:seed,brightness:Brightness.dark,useMaterial3:true),
    themeMode:mode,home:Login(sah:sah,toggle:()=>setState(()=>sah=!sah),theme:setMode,palette:setPalette));}
}
