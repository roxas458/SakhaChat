from pathlib import Path
import plistlib, struct, zlib
def png(path, size):
    def chunk(t, d): return struct.pack('!I',len(d))+t+d+struct.pack('!I',zlib.crc32(t+d)&0xffffffff)
    rows=[]
    for y in range(size):
        row=bytearray([0])
        for x in range(size):
            a,b=x/size,y/size
            bubble=((a-.5)/.32)**2+((b-.46)/.25)**2<=1 or (.23<a<.41 and .55<b<.74 and b<.99-a)
            dot=any((a-c)**2+(b-.46)**2<.025**2 for c in [.35,.5,.65])
            row.extend((255,255,255) if bubble and not dot else (65,88,174))
        rows.append(row)
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('!2I5B',size,size,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows)))+chunk(b'IEND',b''))
p=Path("android/app/src/main/AndroidManifest.xml")
if p.exists():
    s=p.read_text()
    for name in ['INTERNET','RECORD_AUDIO']:
        permission=f'<uses-permission android:name="android.permission.{name}" />'
        if permission not in s:
            i=s.index(">",s.index("<manifest"))+1
            s=s[:i]+"\n    "+permission+s[i:]
    s=s.replace('android:label="sakhachat"','android:label="SakhaChat"')
    if 'android:allowBackup=' not in s: s=s.replace('<application','<application android:allowBackup="false" android:usesCleartextTraffic="false"',1)
    p.write_text(s)
    root=p.parent/'res'
    for density,size in [('mdpi',48),('hdpi',72),('xhdpi',96),('xxhdpi',144),('xxxhdpi',192)]:
        png(root/f'mipmap-{density}'/'ic_launcher.png',size)
    splash=root/'drawable'/'launch_background.xml'
    splash.write_text('<layer-list xmlns:android="http://schemas.android.com/apk/res/android"><item android:drawable="@android:color/white"/><item><bitmap android:gravity="center" android:src="@mipmap/ic_launcher"/></item></layer-list>')
    for gradle in [Path('android/app/build.gradle.kts'),Path('android/app/build.gradle')]:
        if gradle.exists():
            s=gradle.read_text().replace('minSdk = flutter.minSdkVersion','minSdk = 23').replace('minSdkVersion flutter.minSdkVersion','minSdkVersion 23')
            gradle.write_text(s)
p=Path('ios/Runner/Info.plist')
if p.exists():
    data=plistlib.loads(p.read_bytes())
    data.update(CFBundleDisplayName='SakhaChat',NSMicrophoneUsageDescription='Record voice messages you choose to send.',NSPhotoLibraryUsageDescription='Select pictures you choose to share.')
    p.write_bytes(plistlib.dumps(data))
    import json
    catalog=Path('ios/Runner/Assets.xcassets/AppIcon.appiconset')
    for item in json.loads((catalog/'Contents.json').read_text())['images']:
        if 'filename' in item: png(catalog/item['filename'],round(float(item['size'].split('x')[0])*float(item['scale'].rstrip('x'))))
