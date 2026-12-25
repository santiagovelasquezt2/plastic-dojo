"""Reference-left pot pickup and throw strip (rAC 01:06.0 = f0, 60 fps).
Reference frames: ffmpeg -ss 66.0 -t 1.27 -i rACwTMDssIE.mp4 -vf "fps=60000/1001,crop=460:380:470:240" -q:v 2 /tmp/ref/lean/pot_%03d.jpg
Ours: ./play.sh --fixed-fps 60 --script res://tools/render_pad_script.gd -- --script tools/pot_scoop_pad.json --out /tmp/ref/pot_side > /tmp/pot_side.log
"""
import re,os
from PIL import Image,ImageDraw,ImageFont
import numpy as np
F=ImageFont.load_default(20)
pairs=[('reach, 3 before catch',6,7),('catch',9,10),('+3',12,13),('+6',15,16),('+12',21,22),('+21 standing',30,31),('9 before release',43,34),('4 before release',48,39),('2 after release',54,45),('5 after release',57,48)]
pos={}
for l in open('/tmp/pot_side.log'):
    if l.startswith('[PAD]'):
        i=int(l.split()[1]); pos[i]=[float(v) for v in l.split('px=')[1].split(',')]
S=300; out=Image.new('RGB',(5*(2*S+12),2*(S+34)),'black'); d=ImageDraw.Draw(out)
for k,(name,r,o) in enumerate(pairs):
    im=Image.open(f'/tmp/ref/lean/pot_{r+1:03d}.jpg').convert('RGB'); a=np.asarray(im).astype(int)
    # The fighter is the pink hat plus the saturated blue trousers.
    m=((a[...,0]>150)&(a[...,1]<90)&(a[...,2]>90))|((a[...,2]>150)&(a[...,0]<90)&(a[...,1]<140)); m[:,330 if r<40 else 390:]=0
    ys,xs=np.where(m); cx,cy=(np.percentile(xs,2)+np.percentile(xs,98))/2,(np.percentile(ys,1)+np.percentile(ys,99))/2
    w=105 if r<45 else 118
    L=im.crop((int(cx-w),int(cy-w),int(cx+w),int(cy+w))).resize((S,S),3)
    g=Image.open(f'/tmp/ref/pot_side/ours_{o:03d}.jpg'); x,y,p=pos[o]; q=g.size[0]/1920; x*=q;y*=q;p*=q;w=1.3*p
    y-=.15*p
    R=g.crop((int(x-w),int(y-w),int(x+w),int(y+w))).resize((S,S),3)
    X=(k%5)*(2*S+12);Y=(k//5)*(S+34)
    out.paste(L,(X,Y+34));out.paste(R,(X+S,Y+34)); d.text((X+4,Y+6),f'{name}  REFERENCE f{r} | OURS t{o}',fill='yellow',font=F)
D='/workspace/plastic-dojo-rebuild/compare/fp1224/controls/v3'; os.makedirs(D,exist_ok=True); out.save(D+'/pot_scoop_throw_matched.jpg',quality=88); print(out.size)
