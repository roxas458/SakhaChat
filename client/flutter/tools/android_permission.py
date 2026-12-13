from pathlib import Path
p=Path("android/app/src/main/AndroidManifest.xml")
s=p.read_text()
permission='<uses-permission android:name="android.permission.INTERNET" />'
if permission not in s:
    i=s.index(">",s.index("<manifest"))+1
    p.write_text(s[:i]+"\n    "+permission+s[i:])
