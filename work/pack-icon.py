from pathlib import Path
from struct import pack
def block(kind, raw):
    return kind.encode('ascii')+pack('>I',len(raw)+8)+raw
items = {'icp4':'16x16','icp5':'32x32','ic07':'128x128','ic08':'256x256','ic09':'512x512','ic10':'512x512@2x','ic11':'16x16@2x','ic12':'32x32@2x','ic13':'128x128@2x','ic14':'256x256@2x'}
folder=Path('work/AppIcon.iconset')
data=b''.join(block(code,(folder/('icon_'+name+'.png')).read_bytes()) for code,name in items.items())
Path('work/AppIcon.icns').write_bytes(block('icns',data))
